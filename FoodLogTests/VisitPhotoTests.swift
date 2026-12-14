import XCTest
import SwiftData
import UIKit
import ImageIO
import UniformTypeIdentifiers
@testable import FoodLog

@MainActor final class VisitPhotoTests: XCTestCase {
    func image(large: Bool = false) -> Data {
        if large {
            var seed: UInt32 = 42
            let bytes = (0..<(512 * 512 * 4)).map { index -> UInt8 in
                if index % 4 == 3 { return 255 }
                seed = seed &* 1664525 &+ 1013904223
                return UInt8(truncatingIfNeeded: seed >> 24)
            }
            let provider = CGDataProvider(data: Data(bytes) as CFData)!
            let pixels = CGImage(width: 512, height: 512, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 2048, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
            let result = UIImage(cgImage: pixels).jpegData(compressionQuality: 0.9)!
            XCTAssertGreaterThan(result.count, 128_000)
            return result
        }
        return UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image { context in
            UIColor.orange.setFill(); context.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
        }.jpegData(compressionQuality: 0.8)!
    }
    func testSaveEditAndDeletePhotosWithVisit() throws {
        let store = DiaryStore(container: try FoodLogData.container(inMemory: true))
        let place = try store.saveRestaurant(id: UUID(), name: "식당", address: "", latitude: "", longitude: "")
        let id = UUID(), photo = VisitPhotoDraft(id: UUID(), data: image())
        _ = try store.saveVisit(id: id, restaurantID: place.id, visitedAt: .distantPast, memo: "", photos: [photo])
        XCTAssertEqual(try store.photos(for: id).map(\.id), [photo.id])
        _ = try store.saveVisit(id: id, restaurantID: place.id, visitedAt: .distantPast, memo: "메모만 수정")
        XCTAssertEqual(try store.photos(for: id).count, 1)
        _ = try store.saveVisit(id: id, restaurantID: place.id, visitedAt: .distantPast, memo: "", photos: [])
        XCTAssertTrue(try store.photos(for: id).isEmpty)
        _ = try store.saveVisit(id: id, restaurantID: place.id, visitedAt: .distantPast, memo: "", photos: [photo])
        try store.deleteRestaurant(place.id)
        XCTAssertTrue(try store.photos(for: id).isEmpty)
    }
    func testRejectsTooManyOrInvalidPhotosWithoutChangingRecord() throws {
        let store = DiaryStore(container: try FoodLogData.container(inMemory: true))
        let place = try store.saveRestaurant(id: UUID(), name: "식당", address: "", latitude: "", longitude: "")
        for photos in [[VisitPhotoDraft(id: UUID(), data: Data())], (0..<5).map { _ in VisitPhotoDraft(id: UUID(), data: image()) }] {
            XCTAssertThrowsError(try store.saveVisit(id: UUID(), restaurantID: place.id, visitedAt: .distantPast, memo: "", photos: photos))
        }
        XCTAssertTrue(try store.visits().isEmpty)
    }
    func testPhotoCompressionLimitsDimensionsAndRejectsBadData() throws {
        XCTAssertThrowsError(try VisitPhotoImport.compress(Data("bad".utf8)))
        let result = try VisitPhotoImport.compress(image())
        XCTAssertNotNil(UIImage(data: result))
        XCTAssertLessThanOrEqual(result.count, 2_000_000)
    }
    func testV1MigrationAndPhotoPersistenceAcrossReopen() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("diary.store")
        let placeID = UUID(), visitID = UUID()
        try autoreleasepool {
            let schema = Schema(versionedSchema: FoodLogSchemaV1.self)
            let config = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schema, configurations: [config])
            let context = ModelContext(container)
            context.insert(Restaurant(id: placeID, name: "기존 가게", address: "서울", latitude: nil, longitude: nil))
            context.insert(FoodLogSchemaV1.Visit(id: visitID, restaurantID: placeID, visitedAt: .distantPast, memo: "기존 메모", source: "manual"))
            try context.save()
        }
        let photoID = UUID(), data = image(large: true)
        try autoreleasepool {
            let store = DiaryStore(container: try FoodLogData.container(url: url))
            XCTAssertEqual(try store.visits().first?.memo, "기존 메모")
            _ = try store.saveVisit(id: visitID, restaurantID: placeID, visitedAt: .distantPast, memo: "사진 추가", photos: [VisitPhotoDraft(id: photoID, data: data)])
        }
        try autoreleasepool {
            let store = DiaryStore(container: try FoodLogData.container(url: url))
            XCTAssertEqual(try store.photos(for: visitID).first?.data, data)
            XCTAssertEqual(try store.photos(for: visitID).first?.id, photoID)
            try store.deleteVisit(visitID)
            XCTAssertTrue(try store.photos(for: visitID).isEmpty)
        }
    }
    func testConfirmationStoresPhotosOnce() throws {
        let store = DiaryStore(container: try FoodLogData.container(inMemory: true))
        let place = try store.saveRestaurant(id: UUID(), name: "식당", address: "", latitude: "", longitude: "")
        let candidate = try XCTUnwrap(store.receiveEntry(restaurantID: place.id, simulated: true))
        let photo = VisitPhotoDraft(id: UUID(), data: image())
        let visit = try store.confirm(candidateID: candidate.id, restaurantID: place.id, visitedAt: .distantPast, memo: "", photos: [photo])
        let duplicate = try store.confirm(candidateID: candidate.id, restaurantID: place.id, visitedAt: .distantPast, memo: "", photos: [])
        XCTAssertEqual(visit.id, duplicate.id)
        XCTAssertEqual(try store.photos(for: visit.id).count, 1)
    }

    func testReencodingDownsamplesAndStripsLocationMetadata() throws {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 2000, height: 1000), format: {
            let format = UIGraphicsImageRendererFormat(); format.scale = 1; return format
        }())
        let pixels = renderer.image { context in UIColor.green.setFill(); context.fill(CGRect(x: 0, y: 0, width: 2000, height: 1000)) }.cgImage!
        let source = NSMutableData()
        let destination = CGImageDestinationCreateWithData(source, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, pixels, [kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 37.5, kCGImagePropertyGPSLongitude: 127.0]] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let compressed = try VisitPhotoImport.compress(source as Data)
        let imageSource = CGImageSourceCreateWithData(compressed as CFData, nil)!
        let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil)! as NSDictionary
        XCTAssertNil(properties[kCGImagePropertyGPSDictionary])
        XCTAssertLessThanOrEqual((properties[kCGImagePropertyPixelWidth] as! NSNumber).intValue, 1600)
    }
    func testReadOnlyFailureKeepsExistingPhotos() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("photos.store"), id = UUID(), placeID = UUID(), photoID = UUID()
        try autoreleasepool {
            let store = DiaryStore(container: try FoodLogData.container(url: url))
            _ = try store.saveRestaurant(id: placeID, name: "식당", address: "", latitude: "", longitude: "")
            _ = try store.saveVisit(id: id, restaurantID: placeID, visitedAt: .distantPast, memo: "원래 메모", photos: [VisitPhotoDraft(id: photoID, data: image(large: true))])
        }
        let schema = Schema(versionedSchema: FoodLogSchemaV4.self)
        let configuration = ModelConfiguration(schema: schema, url: url, allowsSave: false, cloudKitDatabase: .none)
        let store = DiaryStore(container: try ModelContainer(for: schema, configurations: [configuration]))
        XCTAssertThrowsError(try store.saveVisit(id: id, restaurantID: placeID, visitedAt: .distantPast, memo: "수정", photos: []))
        XCTAssertEqual(try store.photos(for: id).first?.id, photoID)
        XCTAssertEqual(try store.visits().first?.memo, "원래 메모")
        XCTAssertFalse(store.context.hasChanges)
    }

}
