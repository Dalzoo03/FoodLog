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
    @Query(sort: \IgnoredZone.createdAt, order: .reverse) private var ignoredZones: [IgnoredZone]
    @Environment(DiaryStore.self) private var store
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
                Section {
                    Toggle("주변 체류 감지", isOn: Binding(get: { detection.dwellEnabled }, set: { detection.setDwellEnabled($0) }))
                        .accessibilityIdentifier("주변 체류 감지")
                    Text(detection.dwellStatus).font(.subheadline).foregroundStyle(.secondary)
                    ForEach(ignoredZones) { zone in
                        Label("\(zone.label) · 반경 \(Int(zone.radiusMeters))m", systemImage: "house.slash")
                            .swipeActions { Button("삭제", role: .destructive) { store.context.delete(zone); try? store.context.save() } }
                    }
                } header: { Text("어디서든 식사 감지") } footer: {
                    Text("한 곳에 20분~4시간 머문 뒤 떠나면 주변 가게 후보로 \"식사하셨나요?\"를 물어요. 위치 ‘항상’ 허용이 필요해요. 체류 기록은 기기에 저장하며, 확인 화면을 열 때 주변 공공데이터 후보 조회에만 좌표를 전송해요. 무시한 위치는 밀어서 지울 수 있어요.")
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
                    Button("모의 20분 체류 만들기", systemImage: "figure.stand") { detection.simulateDwell() }
                        .accessibilityIdentifier("모의 20분 체류")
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

/// Review one finished stay: nearby public-data places (top 5) plus saved places inside the radius,
/// then hand the pick to VisitEditor. NAVER is never used here.
struct DwellReviewView: View {
    let eventID: UUID
    @Environment(DiaryStore.self) private var store
    @Environment(GeofenceService.self) private var detection
    @Environment(\.dismiss) private var dismiss
    @Query private var events: [DwellEvent]
    @Query(sort: \Restaurant.name) private var places: [Restaurant]
    @State private var nearby: [PublicPlace] = []
    @State private var loading = false
    @State private var lookupError: String?
    @State private var editing: DwellEditTarget?
    @State private var error: String?

    private var event: DwellEvent? { events.first { $0.id == eventID } }
    private func savedNearby(_ event: DwellEvent) -> [(Restaurant, Int)] {
        let radius = Double(DwellPolicy.searchRadius(accuracy: event.horizontalAccuracy))
        return places.compactMap { place in
            guard let lat = place.latitude, let lon = place.longitude else { return nil }
            let d = DwellPolicy.distanceMeters(event.latitude, event.longitude, lat, lon)
            return d <= radius ? (place, Int(d.rounded())) : nil
        }.sorted { $0.1 < $1.1 }
    }

    var body: some View {
        NavigationStack {
            Group {
                if let event {
                    List {
                        Section {
                            Label("\(event.arrivalDate.formatted(date: .abbreviated, time: .shortened)) ~ \(event.departureDate.formatted(date: .omitted, time: .shortened))",
                                  systemImage: "clock")
                            Text("\(Int(event.departureDate.timeIntervalSince(event.arrivalDate) / 60))분 머물렀어요. 맞는 가게를 고르면 바로 기록할 수 있어요.")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        let saved = savedNearby(event)
                        if !saved.isEmpty {
                            Section("내 가게") {
                                ForEach(saved, id: \.0.id) { place, distance in
                                    candidateRow(name: place.name, detail: place.address, distance: distance) {
                                        editing = DwellEditTarget(restaurantID: place.id)
                                    }
                                }
                            }
                        }
                        Section {
                            if loading { ProgressView("주변 가게를 찾고 있어요") }
                            if let lookupError { Text(lookupError).font(.subheadline).foregroundStyle(.secondary) }
                            if !loading && lookupError == nil && nearby.isEmpty {
                                Text("반경 안에서 공공데이터 가게를 찾지 못했어요.").font(.subheadline).foregroundStyle(.secondary)
                            }
                            ForEach(nearby) { place in
                                candidateRow(name: place.name, detail: place.address ?? "", distance: place.distanceMeters) { pick(place) }
                            }
                        } header: { Text("주변 가게 후보") } footer: {
                            Text("같은 건물에 여러 가게가 있을 수 있어요. 층·주소를 확인해 골라 주세요.")
                        }
                        Section {
                            Button("식사 아님", systemImage: "xmark.circle") { close { try store.dismissDwell(eventID) } }
                            Button("이 위치 무시 (집·회사)", systemImage: "house.slash") { close { try store.ignoreDwellLocation(eventID) } }
                                .foregroundStyle(FoodLogStyle.ochre)
                        } footer: { Text("무시한 위치 근처에서는 더 이상 묻지 않아요. 자동 감지 탭에서 지울 수 있어요.") }
                        if let error { Text(error).foregroundStyle(.red) }
                    }
                    .journalForm()
                    .task(id: eventID) { await load(event) }
                } else {
                    ContentUnavailableView("이미 처리한 체류예요", systemImage: "checkmark.circle")
                }
            }
            .navigationTitle("식사하셨나요?").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } } }
            .sheet(item: $editing) { target in
                VisitEditor(restaurantID: target.restaurantID, visitedAt: event?.arrivalDate, onSavedVisitID: { visitID in
                    do {
                        try store.confirmDwell(eventID, visitID: visitID)
                        detection.cancelDwellNotification(eventID)
                        dismiss()
                    } catch { self.error = error.localizedDescription }
                })
            }
        }
    }
    private func candidateRow(name: String, detail: String, distance: Int?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(.body.weight(.medium)).foregroundStyle(FoodLogStyle.ink)
                    if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                }
                Spacer()
                if let distance { Text(formatDistance(distance)).font(.caption.weight(.semibold)).foregroundStyle(FoodLogStyle.accent) }
            }
        }
        .accessibilityIdentifier("체류 후보 \(name)")
    }
    private func load(_ event: DwellEvent) async {
        loading = true; lookupError = nil
        defer { loading = false }
        do {
            nearby = try await PlaceSearchClient.live.searchNearby(latitude: event.latitude, longitude: event.longitude,
                                                                   radiusMeters: DwellPolicy.searchRadius(accuracy: event.horizontalAccuracy), limit: 5)
        } catch {
            guard !Task.isCancelled else { return }
            lookupError = "주변 공공데이터를 불러오지 못했어요. 저장한 가게에서 고르거나 나중에 다시 확인해 주세요."
        }
    }
    private func pick(_ place: PublicPlace) {
        do {
            let saved = try store.restaurantFromPublic(name: place.name, address: place.address,
                                                       latitude: place.validCoordinate?.latitude, longitude: place.validCoordinate?.longitude)
            detection.refresh()
            editing = DwellEditTarget(restaurantID: saved.id)
        } catch { self.error = error.localizedDescription }
    }
    private func close(_ change: () throws -> Void) {
        do { try change(); detection.cancelDwellNotification(eventID); dismiss() }
        catch { self.error = error.localizedDescription }
    }
}
struct DwellEditTarget: Identifiable { let restaurantID: UUID; var id: UUID { restaurantID } }

/// Pending stays shown on the 확인 대기 tab.
struct DwellPendingSection: View {
    @Query(filter: #Predicate<DwellEvent> { $0.status == "pending" }, sort: \DwellEvent.departureDate, order: .reverse)
    private var events: [DwellEvent]
    @State private var selected: DwellRoute?
    var body: some View {
        if !events.isEmpty {
            JournalSectionHeading(title: "머문 곳", detail: "\(events.count)곳 확인 대기")
            ForEach(events) { event in
                Button { selected = DwellRoute(id: event.id) } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        JournalBadge(title: "20분 이상 머문 곳", systemImage: "figure.stand", pending: true)
                        HStack {
                            Text("식사하셨나요?").font(.title3.weight(.semibold)).foregroundStyle(FoodLogStyle.ink)
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                        Text("\(event.arrivalDate.formatted(date: .abbreviated, time: .shortened)) · \(Int(event.departureDate.timeIntervalSince(event.arrivalDate) / 60))분")
                            .font(.caption).foregroundStyle(.secondary)
                    }.journalCard()
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("체류 확인 \(event.id)")
            }
            .sheet(item: $selected) { DwellReviewView(eventID: $0.id) }
        }
    }
}
