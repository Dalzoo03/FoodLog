import SwiftUI
import SwiftData
import CoreLocation
import UserNotifications

struct DetectionView: View {
    @Environment(GeofenceService.self) private var detection
    @Environment(\.openURL) private var openURL
    @Query(sort: \Restaurant.name) private var places: [Restaurant]
    @Query(sort: \NotificationAttempt.reservedAt, order: .reverse) private var attempts: [NotificationAttempt]
    @State private var simulationID: UUID?
    private var locationLabel: String {
        switch detection.locationStatus {
        case .authorizedAlways: return "항상 허용"
        case .authorizedWhenInUse: return "앱 사용 중 · 백그라운드 감지 준비 필요"
        case .denied: return "거부됨 · 수동 기록 가능"
        case .restricted: return "기기에서 제한됨"
        case .notDetermined: return "아직 요청하지 않음"
        @unknown default: return "알 수 없음"
        }
    }
    private var notificationLabel: String {
        switch detection.notificationStatus {
        case .authorized: return "허용됨"
        case .provisional, .ephemeral: return "제한적으로 허용됨"
        case .denied: return "거부됨 · 후보는 계속 보관"
        case .notDetermined: return "아직 요청하지 않음"
        @unknown default: return "알 수 없음"
        }
    }
    private var locationReady: Bool { detection.locationStatus == .authorizedAlways }
    private var notificationReady: Bool {
        [.authorized, .provisional, .ephemeral].contains(detection.notificationStatus)
    }
    private var monitoredPlace: Restaurant? {
        places.first(where: \.monitoringEnabled)
    }
    private func permissionRow(title: String, value: String, ready: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: ready ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(ready ? FoodLogStyle.forest : FoodLogStyle.ochre)
                .accessibilityHidden(true)
            LabeledContent(title) {
                Text(value)
                    .foregroundStyle(ready ? FoodLogStyle.forest : .secondary)
                    .multilineTextAlignment(.trailing)
            }
        }
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        Image(systemName: "location.circle").font(.system(size: 42, weight: .light)).foregroundStyle(FoodLogStyle.forest).accessibilityHidden(true)
                        Text("기억을 돕는\n작은 알림")
                            .font(.system(.title, design: .rounded, weight: .bold)).foregroundStyle(FoodLogStyle.ink)
                    }.padding(.vertical, 8)
                    Text("선택한 가게 근처에서 방문 후보를 준비해요. 위치만으로 식사 여부를 확정하지 않아요.")
                    Text("개발 초기 버전 · 가게 1곳 · 반경 최대 150m").font(.caption).foregroundStyle(.secondary)
                }
                Section("권한") {
                    permissionRow(title: "위치", value: locationLabel, ready: locationReady)
                    permissionRow(title: "정확한 위치", value: detection.fullAccuracy ? "켜짐" : "꺼짐 또는 미허용", ready: detection.fullAccuracy)
                    permissionRow(title: "알림", value: notificationLabel, ready: notificationReady)
                    if detection.locationStatus == .notDetermined { Button("1. 앱 사용 중 위치 허용") { detection.requestLocation() } }
                    if detection.locationStatus == .authorizedWhenInUse { Button("2. 백그라운드 감지를 위해 항상 허용 요청") { detection.requestAlways() } }
                    if detection.notificationStatus == .notDetermined { Button("기록 알림 허용") { Task { await detection.requestNotifications() } } }
                    Button("아이폰 설정 열기", systemImage: "gearshape") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                }
                Section {
                    Picker("감지 희망 가게", selection: Binding(get: { monitoredPlace?.id }, set: { detection.chooseRestaurant($0) })) {
                        Text("자동 감지 끄기").tag(nil as UUID?)
                        ForEach(places.filter { $0.latitude != nil && $0.longitude != nil }) { Text($0.name).tag(Optional($0.id)) }
                    }
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: monitoredPlace == nil ? "pause.circle" : (locationReady && detection.fullAccuracy ? "antenna.radiowaves.left.and.right" : "clock"))
                            .foregroundStyle(monitoredPlace == nil ? Color.secondary : (locationReady && detection.fullAccuracy ? FoodLogStyle.forest : FoodLogStyle.ochre))
                            .accessibilityHidden(true)
                        Text(detection.monitoringStatus)
                            .font(.subheadline)
                            .foregroundStyle(monitoredPlace == nil ? Color.secondary : FoodLogStyle.ink)
                    }
                    Button("실제 상태 다시 확인", systemImage: "arrow.clockwise") { detection.refresh() }
                } header: { Text("감지 대상") } footer: {
                    Text("가게 화면에서 좌표를 먼저 지정해 주세요. 구역 안에서 처음 켜면 후보를 만들지 않아요. 시스템 등록 성공만으로 실제 감지 성공을 뜻하지 않아요.")
                }
                Section("지역 이벤트 진단") {
                    Text(detection.lastEvent).font(.subheadline)
                    Text("지역 진입·이탈은 늦거나 누락될 수 있어요. 실제 아이폰에서 이동하며 검증해야 해요. 상시 GPS나 이동 경로 수집은 사용하지 않아요.").font(.caption).foregroundStyle(.secondary)
                }
                #if DEBUG
                Section {
                    Picker("테스트 가게", selection: $simulationID) {
                        Text("가게 선택").tag(nil as UUID?)
                        ForEach(places) { Text($0.name).tag(Optional($0.id)) }
                    }.accessibilityIdentifier("테스트 가게")
                    Button("모의 진입") { if let simulationID { detection.simulate(restaurantID: simulationID, entry: true) } }.disabled(simulationID == nil)
                    Button("모의 이탈") { if let simulationID { detection.simulate(restaurantID: simulationID, entry: false) } }.disabled(simulationID == nil)
                } header: { Text("개발용 모의 감지") } footer: {
                    Text("실제 위치 감지나 알림 전달을 검증하지 않아요. 권한 없이 후보 저장·확정만 시험하며 테스트 표시가 남아요.")
                }
                #endif
                Section {
                    Text("알림은 하루 최대 3번, 가게별 12시간 간격으로 요청해요. 22시~08시에는 보내지 않아요. 제한 중에도 후보는 남아요.")
                    if let attempt = attempts.first {
                        LabeledContent("최근 알림 처리", value: attempt.status == "requested" ? "요청 성공 · 전달 여부 미확인" : attempt.status == "failed" ? "요청 실패 · 후보 보관" : "요청 예약 · 결과 미확인")
                    }
                } header: { Text("알림 정책") }
            }
            .journalForm()
            .navigationTitle("자동 감지").navigationBarTitleDisplayMode(.inline)
            .onAppear { detection.refresh() }
        }
    }
}
