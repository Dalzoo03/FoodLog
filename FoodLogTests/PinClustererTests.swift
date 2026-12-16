import XCTest
@testable import FoodLog

final class PinClustererTests: XCTestCase {
    func testNearbyPointsMergeAndFarPointsStaySeparate() {
        let points = [CGPoint(x: 100, y: 100), CGPoint(x: 120, y: 110), CGPoint(x: 300, y: 300), CGPoint(x: 105, y: 135)]
        XCTAssertEqual(PinClusterer.cluster(points, radius: 40), [[0, 1, 3], [2]])
    }
    func testRadiusBoundaryIsInclusive() {
        XCTAssertEqual(PinClusterer.cluster([.zero, CGPoint(x: 40, y: 0)], radius: 40), [[0, 1]])
        XCTAssertEqual(PinClusterer.cluster([.zero, CGPoint(x: 40.5, y: 0)], radius: 40), [[0], [1]])
    }
    func testZoomingInSplitsAClusterApart() {
        // Same places, points twice as far apart after zooming in one level.
        let zoomedOut = [CGPoint(x: 0, y: 0), CGPoint(x: 30, y: 0)]
        let zoomedIn = zoomedOut.map { CGPoint(x: $0.x * 2, y: $0.y * 2) }
        XCTAssertEqual(PinClusterer.cluster(zoomedOut).count, 1)
        XCTAssertEqual(PinClusterer.cluster(zoomedIn).count, 2)
    }
    func testNonFinitePointsNeverJoinClusters() {
        let points = [CGPoint(x: 10, y: 10), CGPoint(x: CGFloat.nan, y: 10), CGPoint(x: 12, y: 12)]
        XCTAssertEqual(PinClusterer.cluster(points), [[0, 2], [1]])
        XCTAssertEqual(PinClusterer.cluster([]), [])
    }
}
