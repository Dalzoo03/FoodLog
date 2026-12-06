import XCTest
@testable import FoodLog

@MainActor
final class RepresentativePhotoTests: XCTestCase {
    let day = Date(timeIntervalSince1970: 1_800_000_000)
    let restaurantID = UUID()
    func visit(daysAgo: Double) -> Visit {
        Visit(id: UUID(), restaurantID: restaurantID, visitedAt: day.addingTimeInterval(-daysAgo * 86400), memo: "", source: "manual")
    }

    func testNoPhotosReturnsNil() {
        let visits = [visit(daysAgo: 0), visit(daysAgo: 3)]
        XCTAssertNil(RepresentativePhoto.pick(visits: visits, photos: { _ -> [String] in [] }))
        XCTAssertNil(RepresentativePhoto.pick(visits: [], photos: { _ -> [String] in ["x"] }))
    }

    func testLatestVisitFirstPhotoWins() {
        let latest = visit(daysAgo: 0), older = visit(daysAgo: 5)
        let photos = [latest.id: ["latest-1", "latest-2"], older.id: ["older-1"]]
        let pick = RepresentativePhoto.pick(visits: [older, latest], photos: { photos[$0] ?? [] })
        XCTAssertEqual(pick?.photo, "latest-1")
        XCTAssertEqual(pick?.count, 2)
    }

    func testFallsBackToNewestVisitThatHasPhotos() {
        let latest = visit(daysAgo: 0), middle = visit(daysAgo: 2), oldest = visit(daysAgo: 9)
        let photos = [middle.id: ["middle-1"], oldest.id: ["oldest-1", "oldest-2", "oldest-3"]]
        let pick = RepresentativePhoto.pick(visits: [oldest, latest, middle], photos: { photos[$0] ?? [] })
        XCTAssertEqual(pick?.photo, "middle-1")
        XCTAssertEqual(pick?.count, 1)
    }
}
