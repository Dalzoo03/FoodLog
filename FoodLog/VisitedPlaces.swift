import Foundation
import MapKit

struct VisitedPlaceSummary: Identifiable {
    let restaurant: Restaurant
    let latestVisit: Visit
    let visitCount: Int
    let includesSimulation: Bool
    var id: UUID { restaurant.id }
    var coordinate: CLLocationCoordinate2D? {
        guard let latitude = restaurant.latitude, let longitude = restaurant.longitude,
              latitude.isFinite, longitude.isFinite else { return nil }
        let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        return CLLocationCoordinate2DIsValid(coordinate) ? coordinate : nil
    }

    static func mapRegion(for places: [Self]) -> MKCoordinateRegion? {
        mapRegion(coordinates: places.compactMap(\.coordinate))
    }
    static func mapRegion(coordinates points: [CLLocationCoordinate2D]) -> MKCoordinateRegion? {
        guard let first = points.first else { return nil }
        var south = first.latitude, north = first.latitude
        for point in points.dropFirst() {
            south = min(south, point.latitude); north = max(north, point.latitude)
        }
        let longitudes = points.map { $0.longitude < 0 ? $0.longitude + 360 : $0.longitude }.sorted()
        var largestGap = -Double.infinity, start = longitudes[0]
        for index in longitudes.indices {
            let next = index + 1 < longitudes.count ? longitudes[index + 1] : longitudes[0] + 360
            let gap = next - longitudes[index]
            if gap > largestGap { largestGap = gap; start = next.truncatingRemainder(dividingBy: 360) }
        }
        let width = 360 - largestGap
        let midpoint = (start + width / 2).truncatingRemainder(dividingBy: 360)
        let longitude = midpoint > 180 ? midpoint - 360 : midpoint
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: (south + north) / 2, longitude: longitude),
            span: MKCoordinateSpan(latitudeDelta: min(180, max(0.015, (north - south) * 1.4)),
                                   longitudeDelta: min(360, max(0.015, width * 1.4))))
    }

    static func make(restaurants: [Restaurant], visits: [Visit]) -> [Self] {
        // Snapshot model properties once while accumulating instead of repeatedly reading @Model getters.
        var grouped: [UUID: (latest: Visit, date: Date, id: UUID, count: Int, simulated: Bool)] = [:]
        for visit in visits {
            let restaurantID = visit.restaurantID, date = visit.visitedAt, id = visit.id
            let simulated = visit.source == "simulation"
            if var item = grouped[restaurantID] {
                if date > item.date || (date == item.date && id.uuidString > item.id.uuidString) {
                    item.latest = visit; item.date = date; item.id = id
                }
                item.count += 1; item.simulated = item.simulated || simulated
                grouped[restaurantID] = item
            } else { grouped[restaurantID] = (visit, date, id, 1, simulated) }
        }
        return restaurants.compactMap { restaurant -> (summary: Self, date: Date, name: String, id: String)? in
            guard let item = grouped[restaurant.id] else { return nil }
            return (Self(restaurant: restaurant, latestVisit: item.latest, visitCount: item.count,
                         includesSimulation: item.simulated), item.date, restaurant.name, restaurant.id.uuidString)
        }.sorted { lhs, rhs in
            if lhs.date != rhs.date { return lhs.date > rhs.date }
            let order = lhs.name.localizedStandardCompare(rhs.name)
            return order == .orderedSame ? lhs.id < rhs.id : order == .orderedAscending
        }.map(\.summary)
    }
}

struct MapPlace: Identifiable {
    let restaurant: Restaurant
    let latestVisit: Visit?
    let visitCount: Int
    let includesSimulation: Bool
    var id: UUID { restaurant.id }
    var coordinate: CLLocationCoordinate2D? {
        guard let latitude = restaurant.latitude, let longitude = restaurant.longitude,
              latitude.isFinite, longitude.isFinite else { return nil }
        let point = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        return CLLocationCoordinate2DIsValid(point) ? point : nil
    }
    init(_ summary: VisitedPlaceSummary) {
        restaurant = summary.restaurant; latestVisit = summary.latestVisit
        visitCount = summary.visitCount; includesSimulation = summary.includesSimulation
    }
    init(saved restaurant: Restaurant) {
        self.restaurant = restaurant; latestVisit = nil; visitCount = 0; includesSimulation = false
    }
    static func make(restaurants: [Restaurant], visited: [VisitedPlaceSummary]) -> [Self] {
        let ids = Set(visited.map(\.id))
        let saved = restaurants.filter { !ids.contains($0.id) }.sorted {
            $0.createdAt == $1.createdAt ? $0.id.uuidString < $1.id.uuidString : $0.createdAt > $1.createdAt
        }
        return visited.map(Self.init) + saved.map { Self(saved: $0) }
    }
}

struct MapPinGroup: Identifiable {
    struct ID: Hashable { let latitude: Double; let longitude: Double }
    let id: ID
    var places: [MapPlace]
    var coordinate: CLLocationCoordinate2D { .init(latitude: id.latitude, longitude: id.longitude) }
    var primary: MapPlace { places[0] }
    static func make(places: [VisitedPlaceSummary]) -> [Self] { make(entries: places.map(MapPlace.init)) }
    static func make(entries: [MapPlace]) -> [Self] {
        var groups: [Self] = []
        var indices: [ID: Int] = [:]
        for place in entries {
            guard let coordinate = place.coordinate else { continue }
            let id = ID(latitude: coordinate.latitude, longitude: coordinate.longitude)
            if let index = indices[id] { groups[index].places.append(place) }
            else { indices[id] = groups.count; groups.append(Self(id: id, places: [place])) }
        }
        return groups
    }
}

/// Picks a place's list thumbnail without a schema change: the first photo (by position)
/// of the newest visit that has any photos. Places with no photos at all return nil.
enum RepresentativePhoto {
    static func pick<P>(visits: [Visit], photos: (UUID) -> [P]) -> (photo: P, count: Int)? {
        // Same newest-first order and tie-break as VisitedPlaceSummary.make.
        let ordered = visits.map { ($0.id, $0.visitedAt) }.sorted {
            $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.uuidString > $1.0.uuidString
        }
        for (id, _) in ordered {
            let items = photos(id)
            if let first = items.first { return (first, items.count) }
        }
        return nil
    }
}

/// Screen-space pin clustering: pins whose on-screen points lie within `radius` points of a cluster's
/// first pin join that cluster. Input order is preserved, so the first pin stays the cluster's primary.
/// Non-finite points (off-projection) are each left alone in their own cluster.
enum PinClusterer {
    static let defaultRadius: CGFloat = 40

    static func cluster(_ points: [CGPoint], radius: CGFloat = defaultRadius) -> [[Int]] {
        var clusters: [[Int]] = []
        var anchors: [CGPoint] = []
        for (index, point) in points.enumerated() {
            guard point.x.isFinite, point.y.isFinite else { clusters.append([index]); anchors.append(point); continue }
            if let hit = anchors.firstIndex(where: { anchor in
                anchor.x.isFinite && anchor.y.isFinite && hypot(anchor.x - point.x, anchor.y - point.y) <= radius
            }) {
                clusters[hit].append(index)
            } else {
                clusters.append([index]); anchors.append(point)
            }
        }
        return clusters
    }
}
