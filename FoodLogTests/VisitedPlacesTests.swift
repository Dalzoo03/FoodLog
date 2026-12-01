import XCTest
import SwiftData
@testable import FoodLog

@MainActor
final class VisitedPlacesTests: XCTestCase {
    let day = Date(timeIntervalSince1970: 1_800_000_000)

    func place(_ name: String, latitude: Double? = 37.58, longitude: Double? = 126.98) -> Restaurant {
        Restaurant(id: UUID(), name: name, address: "검증용", latitude: latitude, longitude: longitude)
    }
    func visit(_ restaurant: Restaurant, daysAgo: Double = 0, source: String = "manual") -> Visit {
        Visit(id: UUID(), restaurantID: restaurant.id, visitedAt: day.addingTimeInterval(-daysAgo * 86400), memo: "메모 \(daysAgo)", source: source)
    }
    func testOnePlacePerRestaurantSortedByLatestVisitRatherThanCreationOrName() {
        let older = place("가게 A"), newer = place("가게 Z"), unvisited = place("저장만 한 곳")
        older.updatedAt = day.addingTimeInterval(1000)
        let visits = [visit(older, daysAgo: 4), visit(newer), visit(newer, daysAgo: 7)]
        let places = VisitedPlaceSummary.make(restaurants: [older, newer, unvisited], visits: visits)
        XCTAssertEqual(places.map(\.id), [newer.id, older.id])
        XCTAssertEqual(places.first?.visitCount, 2)
        XCTAssertEqual(places.first?.latestVisit.memo, "메모 0.0")
    }
    func testSameNamedRestaurantsStayDistinctAndPendingDoesNotBecomeAPlace() throws {
        let store = DiaryStore(container: try FoodLogData.container(inMemory: true))
        let first = try store.saveRestaurant(id: UUID(), name: "같은 이름", address: "1호점", latitude: "37.5", longitude: "127")
        let second = try store.saveRestaurant(id: UUID(), name: "같은 이름", address: "2호점", latitude: "37.6", longitude: "127")
        _ = try store.receiveEntry(restaurantID: first.id, now: day, simulated: true)
        XCTAssertTrue(try VisitedPlaceSummary.make(restaurants: store.restaurants(), visits: store.visits()).isEmpty)
        _ = try store.saveVisit(id: UUID(), restaurantID: first.id, visitedAt: day, memo: "", now: day)
        _ = try store.saveVisit(id: UUID(), restaurantID: second.id, visitedAt: day, memo: "", now: day)
        XCTAssertEqual(try VisitedPlaceSummary.make(restaurants: store.restaurants(), visits: store.visits()).count, 2)
    }
    func testMissingOrInvalidCoordinatesKeepHistoryButCannotMakePins() {
        let locations: [(Double?, Double?)] = [(nil, nil), (37, nil), (.nan, 127), (91, 127), (37, 181), (0, 0)]
        let restaurants = locations.map { place("장소", latitude: $0.0, longitude: $0.1) }
        let places = VisitedPlaceSummary.make(restaurants: restaurants, visits: restaurants.map { visit($0) })
        XCTAssertEqual(places.count, 6)
        XCTAssertEqual(places.filter { $0.coordinate != nil }.count, 1)
        XCTAssertEqual(places.first(where: { $0.coordinate != nil })?.coordinate?.latitude, 0)
    }
    func testSimulationIsExplicitAndRemovedRestaurantCannotLeaveAnOrphanPin() {
        let real = place("방문한 곳"), removed = place("삭제된 곳")
        let places = VisitedPlaceSummary.make(restaurants: [real], visits: [visit(real), visit(real, daysAgo: 1, source: "simulation"), visit(removed)])
        XCTAssertEqual(places.count, 1)
        XCTAssertEqual(places.first?.visitCount, 2)
        XCTAssertEqual(places.first?.includesSimulation, true)
    }
    func testMapRegionKeepsStreetContextForSingleAndNearbyPins() throws {
        let first = place("첫 가게", latitude: 37.5, longitude: 127)
        let second = place("옆 가게", latitude: 37.5001, longitude: 127.0001)
        let single = VisitedPlaceSummary.make(restaurants: [first], visits: [visit(first)])
        let oneRegion = try XCTUnwrap(VisitedPlaceSummary.mapRegion(for: single))
        XCTAssertEqual(oneRegion.center.latitude, 37.5, accuracy: 0.000001)
        XCTAssertEqual(oneRegion.span.latitudeDelta, 0.015, accuracy: 0.000001)
        let both = VisitedPlaceSummary.make(restaurants: [first, second], visits: [visit(first), visit(second)])
        let region = try XCTUnwrap(VisitedPlaceSummary.mapRegion(for: both))
        XCTAssertEqual(region.center.latitude, 37.50005, accuracy: 0.000001)
        XCTAssertEqual(region.span.latitudeDelta, 0.015, accuracy: 0.000001)
        XCTAssertNil(VisitedPlaceSummary.mapRegion(for: []))
    }
    func testMapRegionIncludesSeparatedPlacesWithPadding() throws {
        let first = place("남쪽", latitude: 37, longitude: 127)
        let second = place("북쪽", latitude: 38, longitude: 128)
        let places = VisitedPlaceSummary.make(restaurants: [first, second], visits: [visit(first), visit(second)])
        let region = try XCTUnwrap(VisitedPlaceSummary.mapRegion(for: places))
        XCTAssertEqual(region.center.latitude, 37.5, accuracy: 0.000001)
        XCTAssertEqual(region.center.longitude, 127.5, accuracy: 0.000001)
        XCTAssertEqual(region.span.longitudeDelta, 1.4, accuracy: 0.000001)
    }

    func testMapRegionCrossesDateLineWithoutZoomingOutToTheWholeWorld() throws {
        let first = place("동쪽", latitude: -17, longitude: 179.8)
        let second = place("서쪽", latitude: -17.1, longitude: -179.8)
        let summary = VisitedPlaceSummary.make(restaurants: [first, second], visits: [visit(first), visit(second)])
        let region = try XCTUnwrap(VisitedPlaceSummary.mapRegion(for: summary))
        XCTAssertEqual(abs(region.center.longitude), 180, accuracy: 0.000001)
        XCTAssertEqual(region.span.longitudeDelta, 0.56, accuracy: 0.000001)
    }

    func testExactlyOverlappingCoordinatesKeepEveryPlaceSelectableInRecentOrder() {
        let a = Restaurant(id: UUID(), name: "A", address: "", latitude: 37.5, longitude: 127)
        let b = Restaurant(id: UUID(), name: "B", address: "", latitude: 37.5, longitude: 127)
        let c = Restaurant(id: UUID(), name: "No location", address: "", latitude: nil, longitude: nil)
        let visits = [a, b, c].enumerated().map { index, place in
            Visit(id: UUID(), restaurantID: place.id, visitedAt: Date(timeIntervalSince1970: Double(index)), memo: "", source: "manual")
        }
        let groups = MapPinGroup.make(places: VisitedPlaceSummary.make(restaurants: [a, b, c], visits: visits))
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups[0].places.map(\.id), [b.id, a.id])
        XCTAssertEqual(groups[0].primary.id, b.id)
    }

}
