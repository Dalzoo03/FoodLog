import XCTest
import SwiftData
@testable import FoodLog

@MainActor
final class DiaryStoreTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }
    func makeStore() throws -> DiaryStore {
        DiaryStore(container: try FoodLogData.container(inMemory: true))
    }
    func restaurant(_ store: DiaryStore, coordinates: Bool = true) throws -> Restaurant {
        try store.saveRestaurant(id: UUID(), name: "식당", address: "서울",
                                 latitude: coordinates ? "37.5" : "", longitude: coordinates ? "127" : "")
    }
    func testRejectsBlankNameAndInvalidCoordinatePairs() throws {
        let store = try makeStore()
        for (name, lat, lon) in [(" ", "", ""), ("식당", "37", ""), ("식당", "nan", "127"), ("식당", "91", "127"), ("식당", "37", "181")] {
            XCTAssertThrowsError(try store.saveRestaurant(id: UUID(), name: name, address: "", latitude: lat, longitude: lon))
        }
        XCTAssertEqual(try store.restaurants().count, 0)
        let noLocation = try restaurant(store, coordinates: false)
        XCTAssertThrowsError(try store.setMonitoredRestaurant(noLocation.id))
    }
    func testVisitSaveUsesStableIDAndRejectsFutureDate() throws {
        let store = try makeStore(), place = try restaurant(store), id = UUID()
        _ = try store.saveVisit(id: id, restaurantID: place.id, visitedAt: now, memo: "첫 기록", now: now)
        _ = try store.saveVisit(id: id, restaurantID: place.id, visitedAt: now, memo: "수정", now: now)
        XCTAssertEqual(try store.visits().count, 1)
        XCTAssertEqual(try store.visits().first?.memo, "수정")
        XCTAssertThrowsError(try store.saveVisit(id: UUID(), restaurantID: place.id, visitedAt: now.addingTimeInterval(60), memo: "", now: now))
        XCTAssertThrowsError(try store.saveVisit(id: UUID(), restaurantID: place.id, visitedAt: now, memo: String(repeating: "가", count: 2001), now: now))
        XCTAssertEqual(try store.visits().count, 1)
    }
    func testInactiveAndUnknownRegionsDoNotCreateCandidates() throws {
        let store = try makeStore(), place = try restaurant(store)
        XCTAssertNil(try store.receiveEntry(restaurantID: place.id, now: now))
        XCTAssertNil(try store.receiveEntry(restaurantID: UUID(), now: now))
        XCTAssertEqual(try store.candidates().count, 0)
    }
    func testRepeatedEntryMergesAndConfirmationIsIdempotent() throws {
        let store = try makeStore(), place = try restaurant(store)
        try store.setMonitoredRestaurant(place.id)
        let candidate = try XCTUnwrap(store.receiveEntry(restaurantID: place.id, now: now))
        XCTAssertNil(try store.receiveEntry(restaurantID: place.id, now: now.addingTimeInterval(5)))
        XCTAssertEqual(try store.visits().count, 0)
        XCTAssertEqual(try store.candidates().count, 1)
        let first = try store.confirm(candidateID: candidate.id, restaurantID: place.id, visitedAt: now, memo: "", now: now)
        let second = try store.confirm(candidateID: candidate.id, restaurantID: place.id, visitedAt: now, memo: "", now: now)
        XCTAssertEqual(first.id, second.id)
        XCTAssertEqual(try store.visits().count, 1)
        XCTAssertNil(try store.receiveEntry(restaurantID: place.id, now: now.addingTimeInterval(30)))
        try store.receiveExit(restaurantID: place.id, now: now.addingTimeInterval(60))
        XCTAssertNotNil(try store.receiveEntry(restaurantID: place.id, now: now.addingTimeInterval(90)))
    }
    func testPendingSurvivesNewSessionAndStaleSessionAllowsNewCandidate() throws {
        let store = try makeStore(), place = try restaurant(store)
        try store.setMonitoredRestaurant(place.id)
        let candidate = try XCTUnwrap(store.receiveEntry(restaurantID: place.id, now: now))
        try store.receiveExit(restaurantID: place.id, now: now.addingTimeInterval(10))
        XCTAssertNil(try store.receiveEntry(restaurantID: place.id, now: now.addingTimeInterval(20)))
        XCTAssertEqual(try store.candidates().count, 1)
        try store.dismiss(candidateID: candidate.id, now: now)
        XCTAssertNotNil(try store.receiveEntry(restaurantID: place.id, now: now.addingTimeInterval(13 * 3600)))
    }
    func testCorrectionKeepsOriginalSuggestionAndSimulationSource() throws {
        let store = try makeStore(), first = try restaurant(store), second = try restaurant(store)
        let candidate = try XCTUnwrap(store.receiveEntry(restaurantID: first.id, now: now, simulated: true))
        let visit = try store.confirm(candidateID: candidate.id, restaurantID: second.id, visitedAt: now, memo: "정정", now: now)
        XCTAssertEqual(candidate.proposedRestaurantID, first.id)
        XCTAssertEqual(candidate.selectedRestaurantID, second.id)
        XCTAssertEqual(visit.restaurantID, second.id)
        XCTAssertEqual(visit.source, "simulation")
    }
    func testExpiryRejectsConfirmationButPreservesConfirmedVisits() throws {
        let store = try makeStore(), place = try restaurant(store)
        let candidate = try XCTUnwrap(store.receiveEntry(restaurantID: place.id, now: now, simulated: true))
        try store.maintain(now: now.addingTimeInterval(14 * 86400))
        XCTAssertEqual(candidate.status, "expired")
        XCTAssertThrowsError(try store.confirm(candidateID: candidate.id, restaurantID: place.id, visitedAt: now, memo: "", now: now.addingTimeInterval(14 * 86400)))
    }
    func testDeletingVisitDoesNotResurrectConfirmedCandidate() throws {
        let store = try makeStore(), place = try restaurant(store)
        let candidate = try XCTUnwrap(store.receiveEntry(restaurantID: place.id, now: now, simulated: true))
        let visit = try store.confirm(candidateID: candidate.id, restaurantID: place.id, visitedAt: now, memo: "", now: now)
        try store.deleteVisit(visit.id)
        XCTAssertThrowsError(try store.confirm(candidateID: candidate.id, restaurantID: place.id, visitedAt: now, memo: "", now: now))
        XCTAssertEqual(try store.visits().count, 0)
    }
    func testRestaurantDeletionRemovesOnlyRelatedData() throws {
        let store = try makeStore(), first = try restaurant(store), second = try restaurant(store)
        try store.setMonitoredRestaurant(first.id)
        _ = try store.receiveEntry(restaurantID: first.id, now: now)
        _ = try store.saveVisit(id: UUID(), restaurantID: second.id, visitedAt: now, memo: "보존", now: now)
        try store.deleteRestaurant(first.id)
        XCTAssertEqual(try store.restaurants().map(\.id), [second.id])
        XCTAssertEqual(try store.visits().count, 1)
        XCTAssertEqual(try store.candidates().count, 0)
    }
    func testQuietHoursCooldownAndDailyCapKeepCandidates() throws {
        let store = try makeStore(), place = try restaurant(store)
        let noon = calendar.date(from: DateComponents(year: 2026, month: 11, day: 12, hour: 12))!
        let candidate = try XCTUnwrap(store.receiveEntry(restaurantID: place.id, now: noon, simulated: true))
        let night = calendar.date(bySettingHour: 23, minute: 0, second: 0, of: noon)!
        XCTAssertNil(try store.reserveNotification(candidateID: candidate.id, now: night, calendar: calendar))
        let attempt = try XCTUnwrap(store.reserveNotification(candidateID: candidate.id, now: noon, calendar: calendar))
        try store.finishNotification(attempt.id, errorCode: "test-failure")
        XCTAssertNil(try store.reserveNotification(candidateID: candidate.id, now: noon, calendar: calendar))
        try store.dismiss(candidateID: candidate.id, now: noon)
        try store.receiveExit(restaurantID: place.id, now: noon, simulated: true)
        let next = try XCTUnwrap(store.receiveEntry(restaurantID: place.id, now: noon.addingTimeInterval(60), simulated: true))
        XCTAssertNil(try store.reserveNotification(candidateID: next.id, now: noon.addingTimeInterval(60), calendar: calendar))
        for index in 0..<3 {
            let other = try restaurant(store)
            let item = try XCTUnwrap(store.receiveEntry(restaurantID: other.id, now: noon, simulated: true))
            let result = try store.reserveNotification(candidateID: item.id, now: noon, calendar: calendar)
            XCTAssertEqual(result != nil, index < 2)
        }
        XCTAssertEqual(try store.attempts().count, 3)
        XCTAssertEqual(try store.candidates().count, 5)
    }
    func testRecentManualVisitSuppressesNotificationOnly() throws {
        let store = try makeStore(), place = try restaurant(store)
        let noon = calendar.date(from: DateComponents(year: 2026, month: 11, day: 12, hour: 12))!
        _ = try store.saveVisit(id: UUID(), restaurantID: place.id, visitedAt: noon, memo: "", now: noon)
        let candidate = try XCTUnwrap(store.receiveEntry(restaurantID: place.id, now: noon, simulated: true))
        XCTAssertNil(try store.reserveNotification(candidateID: candidate.id, now: noon, calendar: calendar))
        XCTAssertEqual(try store.candidates().count, 1)
    }
    func testCoordinateChangeClosesPhysicalSessionWithoutTouchingSimulation() throws {
        let store = try makeStore(), place = try restaurant(store)
        try store.setMonitoredRestaurant(place.id)
        let first = try XCTUnwrap(store.receiveEntry(restaurantID: place.id, now: now))
        _ = try store.confirm(candidateID: first.id, restaurantID: place.id, visitedAt: now, memo: "", now: now)
        _ = try store.receiveEntry(restaurantID: place.id, now: now, simulated: true)
        _ = try store.saveRestaurant(id: place.id, name: place.name, address: place.address, latitude: "38", longitude: "128")
        XCTAssertNotNil(try store.receiveEntry(restaurantID: place.id, now: now.addingTimeInterval(60)))
        XCTAssertEqual(try store.sessions().filter { $0.isSimulated && $0.state == "open" }.count, 1)
    }
    func testNotificationCleanupPreservesCandidateCreatedDuringSystemLookup() async throws {
        let store = try makeStore(), place = try restaurant(store)
        let stale = try await NotificationCleanup.staleIDs(snapshot: {
            let candidate = try XCTUnwrap(store.receiveEntry(restaurantID: place.id, now: self.now, simulated: true))
            return ["candidate-" + candidate.id.uuidString, "candidate-deleted", "unrelated"]
        }, validIDs: {
            Set(try store.candidates().filter { $0.status == "pending" }.map { "candidate-" + $0.id.uuidString })
        })
        XCTAssertEqual(stale, ["candidate-deleted"])
    }
    func testSaveFailureRollsBackWithoutAddingRestaurant() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("readonly.store")
        do {
            let writable = DiaryStore(container: try FoodLogData.container(url: url))
            _ = try restaurant(writable)
        }
        let schema = Schema(versionedSchema: FoodLogSchemaV4.self)
        let configuration = ModelConfiguration(schema: schema, url: url, allowsSave: false, cloudKitDatabase: .none)
        let store = DiaryStore(container: try ModelContainer(for: schema, configurations: [configuration]))
        XCTAssertThrowsError(try restaurant(store))
        XCTAssertEqual(try store.restaurants().count, 1)
        XCTAssertFalse(store.context.hasChanges)
    }
    func testDiskReopenPreservesVisitAndCandidateLink() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("diary.store")
        var candidateID: UUID!, visitID: UUID!
        do {
            let store = DiaryStore(container: try FoodLogData.container(url: url))
            let place = try restaurant(store)
            let candidate = try XCTUnwrap(store.receiveEntry(restaurantID: place.id, now: now, simulated: true))
            candidateID = candidate.id
            visitID = try store.confirm(candidateID: candidate.id, restaurantID: place.id, visitedAt: now, memo: "재실행", now: now).id
        }
        let reopened = DiaryStore(container: try FoodLogData.container(url: url))
        XCTAssertEqual(try reopened.visits().first?.id, visitID)
        XCTAssertEqual(try reopened.candidates().first(where: { $0.id == candidateID })?.confirmedVisitID, visitID)
        XCTAssertEqual(try reopened.visits().first?.memo, "재실행")
    }
    func testMovingConfirmedVisitPreservesLinkWhenOldSelectedRestaurantIsDeleted() throws {
        let store = try makeStore()
        let proposed = try restaurant(store), selected = try restaurant(store), corrected = try restaurant(store)
        let candidate = try XCTUnwrap(store.receiveEntry(restaurantID: proposed.id, now: now, simulated: true))
        let visit = try store.confirm(candidateID: candidate.id, restaurantID: selected.id, visitedAt: now, memo: "", now: now)
        _ = try store.saveVisit(id: visit.id, restaurantID: corrected.id, visitedAt: now, memo: "정정", now: now)
        XCTAssertEqual(candidate.proposedRestaurantID, proposed.id)
        XCTAssertEqual(candidate.selectedRestaurantID, corrected.id)
        try store.deleteRestaurant(selected.id)
        XCTAssertEqual(try store.candidates().first?.confirmedVisitID, visit.id)
        XCTAssertEqual(try store.visits().first?.restaurantID, corrected.id)
    }

}
@MainActor
final class VisitDetailTests: XCTestCase {
    func testV2StoreMigratesToV3WithEmptyCompanionsAndMenu() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("v2.store")
        let placeID = UUID(), visitID = UUID()
        try autoreleasepool {
            let schema = Schema(versionedSchema: FoodLogSchemaV2.self)
            let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)])
            let context = ModelContext(container)
            context.insert(Restaurant(id: placeID, name: "V2 가게", address: "서울", latitude: nil, longitude: nil))
            context.insert(FoodLogSchemaV1.Visit(id: visitID, restaurantID: placeID, visitedAt: .distantPast, memo: "V2 메모", source: "manual"))
            try context.save()
        }
        try autoreleasepool {
            let store = DiaryStore(container: try FoodLogData.container(url: url))
            let visit = try XCTUnwrap(store.visits().first)
            XCTAssertEqual(visit.memo, "V2 메모")
            XCTAssertEqual(visit.companions, ""); XCTAssertEqual(visit.menu, "")
            _ = try store.saveVisit(id: visitID, restaurantID: placeID, visitedAt: .distantPast, memo: "V2 메모", companions: "엄마", menu: "냉면")
        }
        let reopened = DiaryStore(container: try FoodLogData.container(url: url))
        XCTAssertEqual(try reopened.visits().first?.companions, "엄마")
        XCTAssertEqual(try reopened.visits().first?.menu, "냉면")
    }
    func testCompanionsAndMenuAreTrimmedLimitedAndOptional() throws {
        let store = DiaryStore(container: try FoodLogData.container(inMemory: true))
        let place = try store.saveRestaurant(id: UUID(), name: "식당", address: "", latitude: "", longitude: "")
        let id = UUID()
        _ = try store.saveVisit(id: id, restaurantID: place.id, visitedAt: .distantPast, memo: "", companions: "  회사 동료 ", menu: " 수육 ")
        XCTAssertEqual(try store.visits().first?.companions, "회사 동료")
        XCTAssertEqual(try store.visits().first?.menu, "수육")
        XCTAssertThrowsError(try store.saveVisit(id: id, restaurantID: place.id, visitedAt: .distantPast, memo: "", menu: String(repeating: "가", count: 201)))
        _ = try store.saveVisit(id: UUID(), restaurantID: place.id, visitedAt: .distantPast, memo: "기존 호출")
        XCTAssertEqual(try store.visits().filter { $0.memo == "기존 호출" }.first?.companions, "")
    }
    func testConfirmStoresCompanionsAndMenu() throws {
        let store = DiaryStore(container: try FoodLogData.container(inMemory: true))
        let place = try store.saveRestaurant(id: UUID(), name: "식당", address: "", latitude: "", longitude: "")
        let candidate = try XCTUnwrap(store.receiveEntry(restaurantID: place.id, simulated: true))
        let visit = try store.confirm(candidateID: candidate.id, restaurantID: place.id, visitedAt: .distantPast, memo: "", companions: "친구", menu: "파스타")
        XCTAssertEqual(visit.companions, "친구"); XCTAssertEqual(visit.menu, "파스타")
    }
    func testPublicPickReusesSameNameAndAddress() throws {
        let store = DiaryStore(container: try FoodLogData.container(inMemory: true))
        let first = try store.restaurantFromPublic(name: "을지면옥", address: "서울 중구 1", latitude: 37.56, longitude: 126.99)
        let again = try store.restaurantFromPublic(name: " 을지면옥 ", address: "서울 중구 1 ", latitude: nil, longitude: nil)
        let other = try store.restaurantFromPublic(name: "을지면옥", address: "서울 중구 2", latitude: nil, longitude: nil)
        XCTAssertEqual(first.id, again.id)
        XCTAssertNotEqual(first.id, other.id)
        XCTAssertEqual(first.latitude, 37.56)
        XCTAssertEqual(try store.restaurants().count, 2)
    }
    func testPinImagesAreCachedPerStyle() {
        let key = PinImageCache.Key(title: nil, symbol: "fork.knife", savedOnly: false, selected: false, dark: false)
        let a = PinImageCache.image(key), b = PinImageCache.image(key)
        XCTAssertTrue(a === b)
        let selected = PinImageCache.image(.init(title: nil, symbol: "fork.knife", savedOnly: false, selected: true, dark: false))
        XCTAssertGreaterThan(selected.size.width, a.size.width)
    }
}

@MainActor
final class DwellPolicyTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    func sample(minutes: Double, accuracy: Double = 40, lat: Double = 37.5445, lon: Double = 127.0560, start: Date? = nil) -> DwellSample {
        let arrival = start ?? t0
        return DwellSample(latitude: lat, longitude: lon, horizontalAccuracy: accuracy, arrivalDate: arrival,
                           departureDate: arrival.addingTimeInterval(minutes * 60))
    }
    func testDurationAccuracyAndIncompleteVisits() {
        XCTAssertEqual(DwellPolicy.evaluate(sample(minutes: 19.9), ignoredZones: [], existing: []), .reject(.tooShort))
        XCTAssertEqual(DwellPolicy.evaluate(sample(minutes: 20), ignoredZones: [], existing: []), .accept(radiusMeters: 50))
        XCTAssertEqual(DwellPolicy.evaluate(sample(minutes: 240), ignoredZones: [], existing: []), .accept(radiusMeters: 50))
        XCTAssertEqual(DwellPolicy.evaluate(sample(minutes: 241), ignoredZones: [], existing: []), .reject(.tooLong))
        XCTAssertEqual(DwellPolicy.evaluate(sample(minutes: 30, accuracy: 151), ignoredZones: [], existing: []), .reject(.inaccurate))
        XCTAssertEqual(DwellPolicy.evaluate(sample(minutes: 30, accuracy: -1), ignoredZones: [], existing: []), .reject(.inaccurate))
        var open = sample(minutes: 30); open.departureDate = .distantFuture
        XCTAssertEqual(DwellPolicy.evaluate(open, ignoredZones: [], existing: []), .reject(.incomplete))
        var unknown = sample(minutes: 30); unknown.arrivalDate = .distantPast
        XCTAssertEqual(DwellPolicy.evaluate(unknown, ignoredZones: [], existing: []), .reject(.incomplete))
    }
    func testSearchRadiusClamps() {
        XCTAssertEqual(DwellPolicy.searchRadius(accuracy: 10), 50)
        XCTAssertEqual(DwellPolicy.searchRadius(accuracy: 80.4), 80)
        XCTAssertEqual(DwellPolicy.searchRadius(accuracy: 150), 120)
    }
    func testIgnoredZoneAndDuplicateAreRejected() {
        let home = IgnoredZone(label: "집", latitude: 37.5445, longitude: 127.0560, radiusMeters: 150)
        XCTAssertEqual(DwellPolicy.evaluate(sample(minutes: 30), ignoredZones: [home], existing: []), .reject(.ignoredZone))
        // ~300 m north is outside the zone.
        XCTAssertEqual(DwellPolicy.evaluate(sample(minutes: 30, lat: 37.5472), ignoredZones: [home], existing: []), .accept(radiusMeters: 50))
        let earlier = DwellEvent(latitude: 37.5445, longitude: 127.0560, horizontalAccuracy: 40, arrivalDate: t0,
                                 departureDate: t0.addingTimeInterval(1800), receivedAt: t0)
        XCTAssertEqual(DwellPolicy.evaluate(sample(minutes: 30, start: t0.addingTimeInterval(60)), ignoredZones: [], existing: [earlier]), .reject(.duplicate))
        XCTAssertEqual(DwellPolicy.evaluate(sample(minutes: 30, start: t0.addingTimeInterval(3 * 3600)), ignoredZones: [], existing: [earlier]), .accept(radiusMeters: 50))
    }
    func testNotificationWindowAndDailyCap() {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let noon = calendar.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 12))!
        let night = calendar.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 23))!
        XCTAssertTrue(DwellPolicy.allowsNotification(now: noon, earlierToday: 2, calendar: calendar))
        XCTAssertFalse(DwellPolicy.allowsNotification(now: noon, earlierToday: 3, calendar: calendar))
        XCTAssertFalse(DwellPolicy.allowsNotification(now: night, earlierToday: 0, calendar: calendar))
    }
    func testStoreRecordsConfirmsAndIgnoresStays() throws {
        let store = DiaryStore(container: try FoodLogData.container(inMemory: true))
        XCTAssertNil(try store.recordDwell(sample(minutes: 5)))
        let first = try XCTUnwrap(store.recordDwell(sample(minutes: 30)))
        XCTAssertNil(try store.recordDwell(sample(minutes: 30)), "same stay twice is stored once")
        let second = try XCTUnwrap(store.recordDwell(sample(minutes: 30, start: t0.addingTimeInterval(5 * 3600))))
        try store.confirmDwell(first.id, visitID: UUID())
        XCTAssertEqual(first.status, "confirmed")
        try store.ignoreDwellLocation(second.id, label: "회사")
        XCTAssertEqual(second.status, "dismissed")
        XCTAssertEqual(try store.ignoredZones().first?.label, "회사")
        XCTAssertNil(try store.recordDwell(sample(minutes: 30, start: t0.addingTimeInterval(24 * 3600))), "ignored zone blocks later stays")
    }
    func testV3StoreMigratesToV4() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("v3.store"), placeID = UUID()
        try autoreleasepool {
            let schema = Schema(versionedSchema: FoodLogSchemaV3.self)
            let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)])
            let context = ModelContext(container)
            context.insert(Restaurant(id: placeID, name: "V3 가게", address: "", latitude: nil, longitude: nil))
            let visit = Visit(id: UUID(), restaurantID: placeID, visitedAt: .distantPast, memo: "V3", source: "manual")
            visit.menu = "냉면"
            context.insert(visit)
            try context.save()
        }
        let store = DiaryStore(container: try FoodLogData.container(url: url))
        XCTAssertEqual(try store.visits().first?.menu, "냉면")
        XCTAssertTrue(try store.dwellEvents().isEmpty)
        XCTAssertNotNil(try store.recordDwell(sample(minutes: 30)))
    }
}
