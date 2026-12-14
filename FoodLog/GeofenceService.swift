import CoreLocation
import Observation
import SwiftData
import UIKit
import UserNotifications

struct CandidateRoute: Identifiable { let id: UUID }
struct DwellRoute: Identifiable { let id: UUID }

@MainActor @Observable final class GeofenceService: NSObject, @preconcurrency CLLocationManagerDelegate, UNUserNotificationCenterDelegate {
    let store: DiaryStore
    private let manager = CLLocationManager()
    private let notifications = UNUserNotificationCenter.current()
    var locationStatus: CLAuthorizationStatus = .notDetermined
    var fullAccuracy = false
    var notificationStatus: UNAuthorizationStatus = .notDetermined
    var monitoringStatus = "자동 감지 꺼짐"
    var lastEvent = "아직 수신한 지역 이벤트가 없어요."
    var errorMessage: String?
    var route: CandidateRoute?
    var dwellRoute: DwellRoute?
    static let dwellEnabledKey = "autoVisitDwellEnabled"
    static let dwellNotificationDatesKey = "autoVisitDwellNotificationDates"
    /// Opt-in for CLVisit-based "식사하셨나요?" prompts at any restaurant (needs Always permission).
    var dwellEnabled = UserDefaults.standard.bool(forKey: GeofenceService.dwellEnabledKey)
    var dwellStatus = "주변 체류 감지 꺼짐"
    private let regionPrefix = GeofenceRegion.prefix

    init(store: DiaryStore) {
        self.store = store
        super.init()
        manager.delegate = self
        notifications.delegate = self
        refresh()
    }
    func requestLocation() { manager.requestWhenInUseAuthorization() }
    func requestAlways() { manager.requestAlwaysAuthorization() }
    func requestNotifications() async {
        do { _ = try await notifications.requestAuthorization(options: [.alert, .sound, .badge]) }
        catch { errorMessage = "알림 권한 요청을 완료하지 못했어요. 설정에서 확인해 주세요." }
        await updateNotificationStatus()
    }
    func refresh() {
        locationStatus = manager.authorizationStatus
        fullAccuracy = manager.accuracyAuthorization == .fullAccuracy
        do { try store.maintain(); try reconcile() }
        catch { errorMessage = "저장된 설정을 불러오지 못했어요. 데이터를 보존한 채 다시 시도해 주세요." }
        applyDwellMonitoring()
        Task { await updateNotificationStatus(); await cleanNotifications() }
    }
    private func updateNotificationStatus() async { notificationStatus = await notifications.notificationSettings().authorizationStatus }
    func chooseRestaurant(_ id: UUID?) {
        do { try store.setMonitoredRestaurant(id); refresh() }
        catch { errorMessage = error.localizedDescription }
    }
    func reconcile() throws {
        let target = try store.restaurants().first(where: \.monitoringEnabled)
        let available = CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self)
        let authorized = locationStatus == .authorizedAlways && fullAccuracy && CLLocationManager.locationServicesEnabled()
        let desired = target.flatMap { GeofenceRegion.make(for: $0, maximumRadius: manager.maximumRegionMonitoringDistance) }
        for region in manager.monitoredRegions where region.identifier.hasPrefix(regionPrefix) {
            if !authorized || !available || region.identifier != desired?.identifier { manager.stopMonitoring(for: region) }
        }
        guard let target else { monitoringStatus = "자동 감지 꺼짐"; return }
        guard available else { monitoringStatus = "이 기기에서는 지역 감지를 사용할 수 없어요."; return }
        guard authorized else {
            monitoringStatus = "설정 대기 · 위치 ‘항상’ 및 정확한 위치가 필요해요."
            return
        }
        guard let region = desired else { monitoringStatus = "유효한 좌표와 감지 반경이 필요해요."; return }
        if manager.monitoredRegions.contains(where: { GeofenceRegion.matches($0, restaurant: target, maximumRadius: manager.maximumRegionMonitoringDistance) }) {
            monitoringStatus = "시스템 등록 확인 · 실제 감지는 현장 확인 필요"
            return
        }
        monitoringStatus = "시스템 등록 요청 중"
        manager.startMonitoring(for: region)
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { refresh() }

    // MARK: CLVisit dwell detection
    func setDwellEnabled(_ enabled: Bool) {
        dwellEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Self.dwellEnabledKey)
        if enabled && locationStatus != .authorizedAlways { requestAlways() }
        applyDwellMonitoring()
    }
    private func applyDwellMonitoring() {
        // stop/start are idempotent; visit monitoring relaunches the app in the background when a stay ends.
        guard dwellEnabled else { manager.stopMonitoringVisits(); dwellStatus = "주변 체류 감지 꺼짐"; return }
        guard locationStatus == .authorizedAlways else {
            manager.stopMonitoringVisits(); dwellStatus = "설정 대기 · 위치 ‘항상’ 허용이 필요해요."; return
        }
        manager.startMonitoringVisits()
        dwellStatus = "켜짐 · 20분 이상 머문 뒤 떠나면 확인을 요청해요."
    }
    func locationManager(_ manager: CLLocationManager, didVisit visit: CLVisit) {
        guard dwellEnabled else { return }
        handleDwell(DwellSample(latitude: visit.coordinate.latitude, longitude: visit.coordinate.longitude,
                                horizontalAccuracy: visit.horizontalAccuracy,
                                arrivalDate: visit.arrivalDate, departureDate: visit.departureDate), simulated: false)
    }
    func handleDwell(_ sample: DwellSample, simulated: Bool) {
        do {
            guard let event = try store.recordDwell(sample) else {
                lastEvent = (simulated ? "모의 체류" : "체류 이벤트") + " · 조건(20분~4시간, 정확도, 무시 구역, 중복)에 맞지 않아 건너뛰었어요."
                return
            }
            lastEvent = (simulated ? "모의 체류 저장 · " : "체류 저장 · ") + Date.now.formatted(date: .omitted, time: .shortened)
            // Simulated stays are saved for review but never fire a real local notification.
            if !simulated { Task { await notifyDwell(event.id) } }
        } catch { errorMessage = "체류 기록을 저장하지 못했어요." }
    }
    #if DEBUG
    /// Creates a finished 25-minute stay at the last known location (or 성수동) to test the whole flow.
    func simulateDwell() {
        let here = manager.location?.coordinate ?? CLLocationCoordinate2D(latitude: 37.5445, longitude: 127.0560)
        handleDwell(DwellSample(latitude: here.latitude, longitude: here.longitude, horizontalAccuracy: 40,
                                arrivalDate: .now.addingTimeInterval(-25 * 60), departureDate: .now), simulated: true)
    }
    #endif
    /// Dwell prompts sent today; region alerts count these against the shared 3-per-day budget.
    private func dwellAlertDates(on now: Date, calendar: Calendar) -> [Date] {
        (UserDefaults.standard.array(forKey: Self.dwellNotificationDatesKey) as? [Date] ?? []).filter { calendar.isDate($0, inSameDayAs: now) }
    }
    private func notifyDwell(_ id: UUID) async {
        let settings = await notifications.notificationSettings()
        guard [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus) else { return }
        let calendar = Calendar.current, now = Date.now
        let dates = dwellAlertDates(on: now, calendar: calendar)
        let regionAlerts = ((try? store.attempts()) ?? []).filter { calendar.isDate($0.reservedAt, inSameDayAs: now) }.count
        guard DwellPolicy.allowsNotification(now: now, earlierToday: dates.count + regionAlerts, calendar: calendar) else { return }
        UserDefaults.standard.set(dates + [now], forKey: Self.dwellNotificationDatesKey)
        let content = UNMutableNotificationContent()
        content.title = "방금 머문 곳에서 식사하셨나요?"
        content.body = "주변 가게 후보를 준비했어요. 맞는 곳을 골라 기록해 보세요."
        content.sound = .default
        content.userInfo = ["dwellID": id.uuidString]
        do { try await notifications.add(UNNotificationRequest(identifier: "dwell-" + id.uuidString, content: content, trigger: nil)) }
        catch { errorMessage = "알림 요청에 실패했어요. 체류 기록은 확인 대기에 보관했어요." }
    }
    func cancelDwellNotification(_ id: UUID) {
        let ids = ["dwell-" + id.uuidString]
        notifications.removePendingNotificationRequests(withIdentifiers: ids)
        notifications.removeDeliveredNotifications(withIdentifiers: ids)
    }
    func locationManager(_ manager: CLLocationManager, didStartMonitoringFor region: CLRegion) {
        guard activeRestaurant(for: region) != nil else { manager.stopMonitoring(for: region); return }
        monitoringStatus = "시스템 등록 성공 · 실제 감지는 현장 확인 필요"
        manager.requestState(for: region)
    }
    func locationManager(_ manager: CLLocationManager, didDetermineState state: CLRegionState, for region: CLRegion) {
        guard activeRestaurant(for: region) != nil else { return }
        // Initial state is diagnostic only: registering while inside is not a new visit.
        lastEvent = state == .inside ? "현재 구역 안 · 첫 등록 상태 확인으로 후보를 만들지 않았어요." : "현재 구역 밖 또는 상태 미확인"
    }
    private func activeRestaurant(for region: CLRegion) -> UUID? {
        guard region.identifier.hasPrefix(regionPrefix), locationStatus == .authorizedAlways, fullAccuracy,
              let id = GeofenceRegion.restaurantID(from: region) else { return nil }
        do {
            guard let place = try store.restaurant(id),
                  GeofenceRegion.matches(region, restaurant: place, maximumRadius: manager.maximumRegionMonitoringDistance) else { return nil }
            return id
        } catch { errorMessage = "감지 대상 정보를 읽지 못했어요."; return nil }
    }
    func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        guard let id = activeRestaurant(for: region) else { return }
        do {
            let candidate = try store.receiveEntry(restaurantID: id)
            lastEvent = "진입 이벤트 수신 · " + Date.now.formatted(date: .omitted, time: .standard)
            if let candidate { Task { await notify(candidate.id) } }
        } catch { errorMessage = "방문 후보를 저장하지 못했어요. 알림을 요청하지 않았어요." }
    }
    func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        guard let id = activeRestaurant(for: region) else { return }
        do {
            try store.receiveExit(restaurantID: id)
            lastEvent = "이탈 이벤트 수신 · " + Date.now.formatted(date: .omitted, time: .standard)
        } catch { errorMessage = "이탈 상태를 저장하지 못했어요." }
    }
    func locationManager(_ manager: CLLocationManager, monitoringDidFailFor region: CLRegion?, withError error: Error) {
        if let region, activeRestaurant(for: region) == nil { return }
        monitoringStatus = "지역 등록 또는 감지 실패 (코드 \((error as NSError).code))"
    }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        errorMessage = "위치 서비스 오류 (코드 \((error as NSError).code)). 수동 기록은 계속 사용할 수 있어요."
    }
    func simulate(restaurantID: UUID, entry: Bool) {
        do {
            if entry {
                let candidate = try store.receiveEntry(restaurantID: restaurantID, simulated: true)
                lastEvent = candidate == nil ? "모의 진입 · 기존 세션 또는 후보 유지" : "모의 진입 · 테스트 후보 저장 (알림 없음)"
            } else {
                try store.receiveExit(restaurantID: restaurantID, simulated: true)
                lastEvent = "모의 이탈 · 테스트 세션 종료"
            }
        } catch { errorMessage = error.localizedDescription }
    }
    static func submitNotification(add: () async throws -> Void, record: (String?) throws -> Void) async throws -> Bool {
        let errorCode: String?
        do { try await add(); errorCode = nil }
        catch { errorCode = "notification-\((error as NSError).code)" }
        // A persistence failure leaves the reservation unknown; it must not invent a scheduler failure.
        try record(errorCode)
        return errorCode == nil
    }
    private func notify(_ candidateID: UUID) async {
        let settings = await notifications.notificationSettings()
        guard [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus) else { return }
        do {
            guard let candidate = try store.candidates().first(where: { $0.id == candidateID && $0.status == "pending" && !$0.isSimulated }),
                  let place = try store.restaurants().first(where: { $0.id == candidate.proposedRestaurantID && $0.monitoringEnabled }),
                  let attempt = try store.reserveNotification(candidateID: candidateID,
                                                             otherAlertsToday: dwellAlertDates(on: .now, calendar: .current).count) else { return }
            let attemptID = attempt.id
            let content = UNMutableNotificationContent()
            content.title = "방문 기록을 남길까요?"
            content.body = "\(place.name) 근처에 있었어요. 실제 방문 여부를 확인해 주세요."
            content.sound = .default
            content.userInfo = ["candidateID": candidateID.uuidString]
            let request = UNNotificationRequest(identifier: attempt.requestID, content: content, trigger: nil)
            let submitted = try await Self.submitNotification(add: { try await self.notifications.add(request) }, record: {
                try self.store.finishNotification(attemptID, errorCode: $0)
            })
            if !submitted { errorMessage = "알림 요청에 실패했어요. 방문 후보는 확인 대기에 보관했어요." }
            await cleanNotifications()
        } catch { errorMessage = "알림 처리 상태를 저장하지 못했어요. 확인 대기 목록을 확인해 주세요." }
    }
    func cancelNotification(candidateID: UUID) {
        let ids = ["candidate-" + candidateID.uuidString]
        notifications.removePendingNotificationRequests(withIdentifiers: ids)
        notifications.removeDeliveredNotifications(withIdentifiers: ids)
    }
    func cleanNotifications() async {
        do {
            let stale = try await NotificationCleanup.staleIDs(snapshot: {
                let pending = await self.notifications.pendingNotificationRequests().map(\.identifier)
                let delivered = await self.notifications.deliveredNotifications().map { $0.request.identifier }
                return pending + delivered
            }, validIDs: {
                let enabledIDs = Set(try self.store.restaurants().filter(\.monitoringEnabled).map(\.id))
                let dwells = try self.store.dwellEvents().filter { $0.status == "pending" }.map { "dwell-" + $0.id.uuidString }
                return Set(try self.store.candidates().filter { candidate in
                    candidate.status == "pending" && enabledIDs.contains(candidate.proposedRestaurantID)
                }.map { "candidate-" + $0.id.uuidString } + dwells)
            })
            notifications.removePendingNotificationRequests(withIdentifiers: stale)
            notifications.removeDeliveredNotifications(withIdentifiers: stale)
        } catch { errorMessage = "이전 알림을 정리하지 못했어요. 다시 시도해 주세요." }
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        let value = response.notification.request.content.userInfo["candidateID"] as? String
        if let value, let id = UUID(uuidString: value) { Task { @MainActor in self.route = CandidateRoute(id: id) } }
        if let value = response.notification.request.content.userInfo["dwellID"] as? String, let id = UUID(uuidString: value) {
            Task { @MainActor in self.dwellRoute = DwellRoute(id: id) }
        }
        completionHandler()
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
