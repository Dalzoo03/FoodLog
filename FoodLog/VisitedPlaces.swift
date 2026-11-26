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
        let points = places.compactMap(\.coordinate)
        guard let first = points.first else { return nil }
        var south = first.latitude, north = first.latitude
        var west = first.longitude, east = first.longitude
        for point in points.dropFirst() {
            south = min(south, point.latitude); north = max(north, point.latitude)
            west = min(west, point.longitude); east = max(east, point.longitude)
        }
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: (south + north) / 2, longitude: (west + east) / 2),
            span: MKCoordinateSpan(latitudeDelta: min(180, max(0.015, (north - south) * 1.4)),
                                   longitudeDelta: min(360, max(0.015, (east - west) * 1.4))))
    }

    static func make(restaurants: [Restaurant], visits: [Visit]) -> [Self] {
        let grouped = Dictionary(grouping: visits, by: \.restaurantID)
        return restaurants.compactMap { restaurant -> Self? in
            guard let records = grouped[restaurant.id],
                  let latest = records.max(by: { lhs, rhs in
                      lhs.visitedAt == rhs.visitedAt ? lhs.id.uuidString < rhs.id.uuidString : lhs.visitedAt < rhs.visitedAt
                  }) else { return nil }
            return Self(restaurant: restaurant, latestVisit: latest, visitCount: records.count,
                        includesSimulation: records.contains { $0.source == "simulation" })
        }.sorted { lhs, rhs in
            if lhs.latestVisit.visitedAt != rhs.latestVisit.visitedAt { return lhs.latestVisit.visitedAt > rhs.latestVisit.visitedAt }
            let order = lhs.restaurant.name.localizedStandardCompare(rhs.restaurant.name)
            return order == .orderedSame ? lhs.id.uuidString < rhs.id.uuidString : order == .orderedAscending
        }
    }
}
