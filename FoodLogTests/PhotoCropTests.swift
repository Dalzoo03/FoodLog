import XCTest
import UIKit
@testable import FoodLog

final class PhotoCropTests: XCTestCase {
    let size = CGSize(width: 1600, height: 1200)
    let wide: CGFloat = 16.0 / 10.0

    func testDefaultIsLargestCenteredRect() {
        let rect = PhotoCrop.rect(imageSize: size, aspect: wide, zoom: 1, offset: .zero)
        XCTAssertEqual(rect, CGRect(x: 0, y: 100, width: 1600, height: 1000))
        let square = PhotoCrop.rect(imageSize: size, aspect: 1, zoom: 1, offset: .zero)
        XCTAssertEqual(square, CGRect(x: 200, y: 0, width: 1200, height: 1200))
    }

    func testZoomShrinksAndOffsetMovesCentre() {
        let rect = PhotoCrop.rect(imageSize: size, aspect: wide, zoom: 2, offset: CGSize(width: 100, height: -50))
        XCTAssertEqual(rect.size, CGSize(width: 800, height: 500))
        XCTAssertEqual(rect.midX, 900); XCTAssertEqual(rect.midY, 550)
    }

    func testZoomAndOffsetAreClampedInsideImage() {
        let tooFar = PhotoCrop.rect(imageSize: size, aspect: wide, zoom: 2, offset: CGSize(width: 9999, height: -9999))
        XCTAssertEqual(tooFar, CGRect(x: 800, y: 0, width: 800, height: 500))
        let overZoom = PhotoCrop.rect(imageSize: size, aspect: wide, zoom: 10, offset: .zero)
        XCTAssertEqual(overZoom.width, 400) // capped at 4x
        let underZoom = PhotoCrop.rect(imageSize: size, aspect: wide, zoom: 0.2, offset: .zero)
        XCTAssertEqual(underZoom.width, 1600) // floored at 1x
        XCTAssertEqual(PhotoCrop.clampedOffset(imageSize: size, aspect: wide, zoom: 1, offset: CGSize(width: 500, height: 500)),
                       CGSize(width: 0, height: 100))
    }

    func testCropProducesAspectSizedJPEG() throws {
        let image = UIGraphicsImageRenderer(size: size, format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }())
            .image { context in UIColor.systemGreen.setFill(); context.fill(CGRect(origin: .zero, size: size)) }
        let data = try PhotoCrop.crop(image, aspect: wide, zoom: 2, offset: .zero)
        let output = try XCTUnwrap(UIImage(data: data))
        XCTAssertEqual(output.size.width / output.size.height, wide, accuracy: 0.01)
        XCTAssertEqual(output.size.width, 800)
    }
}
