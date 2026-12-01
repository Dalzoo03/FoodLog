import XCTest
@testable import FoodLog

@MainActor
final class ProjectionPerformanceTests: XCTestCase {
    func testLargeHistoryProjection() {
        let restaurants = (0..<100).map { index in
            Restaurant(id: UUID(), name: "가게 \(index)", address: "검증용",
                       latitude: 37.5 + Double(index) / 1000, longitude: 127)
        }
        let visits = (0..<10000).map { index in
            Visit(id: UUID(), restaurantID: restaurants[index % 100].id,
                  visitedAt: Date(timeIntervalSince1970: 1_700_000_000 + Double(index)), memo: "검증용", source: "manual")
        }
        measure {
            let result = VisitedPlaceSummary.make(restaurants: restaurants, visits: visits)
            XCTAssertEqual(result.count, 100)
            XCTAssertEqual(result.reduce(0) { $0 + $1.visitCount }, 10000)
        }
    }
}
