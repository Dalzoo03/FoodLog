import XCTest
@testable import FoodLog

final class SavedMapPlaceTests: XCTestCase {
    func testSavedPlaceAppearsWithoutInventingAVisit() {
        let visited = Restaurant(id: UUID(), name: "다녀온 곳", address: "", latitude: 37.5, longitude: 127)
        let saved = Restaurant(id: UUID(), name: "저장한 곳", address: "", latitude: 37.6, longitude: 127.1)
        let visit = Visit(id: UUID(), restaurantID: visited.id, visitedAt: .now, memo: "내 메모", source: "manual")
        let summaries = VisitedPlaceSummary.make(restaurants: [saved, visited], visits: [visit])
        let entries = MapPlace.make(restaurants: [saved, visited], visited: summaries)
        XCTAssertEqual(entries.map(\.id), [visited.id, saved.id])
        XCTAssertEqual(entries[1].visitCount, 0)
        XCTAssertNil(entries[1].latestVisit)
        XCTAssertEqual(MapPinGroup.make(entries: entries).count, 2)
    }
    func testRemovingLastVisitKeepsSavedPlaceAndCoordinates() {
        let place = Restaurant(id: UUID(), name: "내 기록 이름", address: "직접 쓴 주소", latitude: 37.5, longitude: 127)
        let entries = MapPlace.make(restaurants: [place], visited: [])
        XCTAssertEqual(entries.first?.id, place.id)
        XCTAssertEqual(entries.first?.coordinate?.latitude, 37.5)
        XCTAssertEqual(entries.first?.visitCount, 0)
    }
}
