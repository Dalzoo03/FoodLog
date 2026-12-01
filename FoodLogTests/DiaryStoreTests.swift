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
        let schema = Schema(versionedSchema: FoodLogSchemaV2.self)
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
