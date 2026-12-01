import XCTest
import CoreLocation
@testable import FoodLog

@MainActor
final class QualityRegressionTests: XCTestCase {
    enum SaveFailure: Error { case disk }

    func testSuccessfulNotificationIsNotReclassifiedWhenOutcomeSaveFails() async {
        var outcomes: [String?] = []
        do {
            _ = try await GeofenceService.submitNotification(add: {}, record: { code in
                outcomes.append(code)
                throw SaveFailure.disk
            })
            XCTFail("The persistence failure must reach the caller")
        } catch { XCTAssertTrue(error is SaveFailure) }
        XCTAssertEqual(outcomes.count, 1)
        XCTAssertNil(outcomes.first!)
    }
    func testFailedNotificationRecordsTheSchedulerFailureOnce() async throws {
        var outcomes: [String?] = []
        let success = try await GeofenceService.submitNotification(add: {
            throw NSError(domain: "scheduler", code: 17)
        }, record: { outcomes.append($0) })
        XCTAssertFalse(success)
        XCTAssertEqual(outcomes.count, 1)
        XCTAssertEqual(outcomes.first!, "notification-17")
    }
    func testCoordinateRevisionRejectsOldRegionWithoutReusingItsIdentifier() throws {
        let place = Restaurant(id: UUID(), name: "식당", address: "", latitude: 37.5, longitude: 127)
        place.monitoringEnabled = true
        let first = try XCTUnwrap(GeofenceRegion.make(for: place, maximumRadius: 1000))
        XCTAssertTrue(GeofenceRegion.matches(first, restaurant: place, maximumRadius: 1000))
        place.latitude = 37.6
        let changed = try XCTUnwrap(GeofenceRegion.make(for: place, maximumRadius: 1000))
        XCTAssertNotEqual(first.identifier, changed.identifier)
        XCTAssertEqual(GeofenceRegion.restaurantID(from: changed), place.id)
        XCTAssertFalse(GeofenceRegion.matches(first, restaurant: place, maximumRadius: 1000))
        XCTAssertEqual(changed.radius, 150)
        let limited = try XCTUnwrap(GeofenceRegion.make(for: place, maximumRadius: 100))
        XCTAssertEqual(limited.radius, 100)
        place.monitoringEnabled = false
        XCTAssertNil(GeofenceRegion.make(for: place, maximumRadius: 1000))
    }
    func testInvalidCoordinatesNeverReachRegionMonitoring() {
        let place = Restaurant(id: UUID(), name: "식당", address: "", latitude: .nan, longitude: 127)
        place.monitoringEnabled = true
        XCTAssertNil(GeofenceRegion.make(for: place, maximumRadius: 1000))
        place.latitude = 37.5
        XCTAssertNil(GeofenceRegion.make(for: place, maximumRadius: 0))
        let unrelated = CLCircularRegion(center: .init(latitude: 37.5, longitude: 127), radius: 150, identifier: "unrelated")
        XCTAssertNil(GeofenceRegion.restaurantID(from: unrelated))
    }
    func testVisitFormattingKeepsTheRecordedLocalDayAfterTravel() throws {
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-11-26T15:30:00Z"))
        let visit = Visit(id: UUID(), restaurantID: UUID(), visitedAt: date, memo: "", source: "manual")
        visit.visitTimeZoneID = "Asia/Seoul"
        var style = Date.FormatStyle(date: .abbreviated, time: .shortened)
        style.locale = Locale(identifier: "en_US_POSIX")
        style.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        XCTAssertTrue(visit.formatted(style).contains("Nov 27"))
        XCTAssertEqual(visit.recordedTimeZone.identifier, "Asia/Seoul")
    }
}

final class ControlledLocationManager: CLLocationManager {
    var status: CLAuthorizationStatus = .authorizedWhenInUse
    var locationRequests = 0
    var permissionRequests = 0
    var cancellations = 0
    override var authorizationStatus: CLAuthorizationStatus { status }
    override func requestLocation() { locationRequests += 1 }
    override func requestWhenInUseAuthorization() { permissionRequests += 1 }
    override func stopUpdatingLocation() { cancellations += 1 }
}

@MainActor
final class ForegroundLocationTests: XCTestCase {
    func testDuplicateAuthorizationCallbacksDoNotRestartAnActiveFix() {
        let manager = ControlledLocationManager()
        let location = ForegroundMapLocation(manager: manager)
        location.locate(requestPermission: false)
        location.locationManagerDidChangeAuthorization(manager)
        XCTAssertEqual(manager.locationRequests, 1)
        XCTAssertTrue(location.isLoading)
        location.locationManager(manager, didUpdateLocations: [CLLocation(latitude: 37.5, longitude: 127)])
        XCTAssertEqual(location.fixSequence, 1)
    }
    func testPermissionRevocationStopsPendingLookupAndAllowsRetry() {
        let manager = ControlledLocationManager()
        let location = ForegroundMapLocation(manager: manager)
        location.locate(requestPermission: false)
        XCTAssertTrue(location.isLoading)
        manager.status = .denied
        location.refreshAuthorization()
        XCTAssertFalse(location.isLoading)
        manager.status = .authorizedWhenInUse
        location.locate(requestPermission: true)
        XCTAssertEqual(manager.locationRequests, 2)
    }
    func testUnsolicitedOrCancelledFixCannotRecenterTheMap() {
        let manager = ControlledLocationManager()
        let location = ForegroundMapLocation(manager: manager)
        let fix = CLLocation(latitude: 37.5, longitude: 127)
        location.locationManager(manager, didUpdateLocations: [fix])
        XCTAssertNil(location.coordinate)
        location.locate(requestPermission: true)
        location.cancel()
        location.cancel()
        XCTAssertEqual(manager.cancellations, 1)
        location.locationManager(manager, didUpdateLocations: [fix])
        XCTAssertNil(location.coordinate)
        XCTAssertEqual(location.fixSequence, 0)
        XCTAssertFalse(location.isLoading)
    }
    func testPermissionIsRequestedOnlyForExplicitActionAndFixCanRepeat() {
        let manager = ControlledLocationManager(); manager.status = .notDetermined
        let location = ForegroundMapLocation(manager: manager)
        location.locate(requestPermission: false)
        XCTAssertEqual(manager.permissionRequests, 0)
        location.locate(requestPermission: true)
        XCTAssertEqual(manager.permissionRequests, 1)
        manager.status = .authorizedWhenInUse
        location.locationManagerDidChangeAuthorization(manager)
        let fix = CLLocation(latitude: 37.5, longitude: 127)
        location.locationManager(manager, didUpdateLocations: [fix])
        location.locate(requestPermission: true)
        location.locationManager(manager, didUpdateLocations: [fix])
        XCTAssertEqual(location.fixSequence, 2)
        XCTAssertEqual(manager.locationRequests, 2)
    }
}
