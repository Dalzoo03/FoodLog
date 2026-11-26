import SwiftUI
import SwiftData
import MapKit

struct RestaurantEditor: View {
    let place: Restaurant?
    var onSaved: ((UUID) -> Void)?
    @Environment(DiaryStore.self) private var store
    @Environment(GeofenceService.self) private var detection
    @Environment(\.dismiss) private var dismiss
    @State private var id: UUID
    @State private var name: String
    @State private var address: String
    @State private var latitude: String
    @State private var longitude: String
    @State private var selectingPoint = false
    @State private var error: String?
    @State private var discard = false

    init(place: Restaurant? = nil, onSaved: ((UUID) -> Void)? = nil) {
        self.place = place; self.onSaved = onSaved
        _id = State(initialValue: place?.id ?? UUID())
        _name = State(initialValue: place?.name ?? "")
        _address = State(initialValue: place?.address ?? "")
        _latitude = State(initialValue: place?.latitude.map { String($0) } ?? "")
        _longitude = State(initialValue: place?.longitude.map { String($0) } ?? "")
    }
    private var changed: Bool {
        name != (place?.name ?? "") || address != (place?.address ?? "") || latitude != (place?.latitude.map { String($0) } ?? "") || longitude != (place?.longitude.map { String($0) } ?? "")
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label("이름만 있어도 충분해요", systemImage: "storefront")
                        .font(.headline).foregroundStyle(FoodLogStyle.forest)
                    Text("가게를 저장하고, 이곳에서의 식사를 모아보세요.").font(.subheadline).foregroundStyle(.secondary)
                }
                Section("가게") {
                    TextField("가게 이름", text: $name).accessibilityIdentifier("가게 이름")
                    TextField("주소 또는 지점 (선택)", text: $address)
                }
                Section {
                    Button("지도에서 위치 지정", systemImage: "map") { selectingPoint = true }
                    TextField("위도", text: $latitude).keyboardType(.numbersAndPunctuation).accessibilityIdentifier("위도")
                    TextField("경도", text: $longitude).keyboardType(.numbersAndPunctuation).accessibilityIdentifier("경도")
                    if !latitude.isEmpty || !longitude.isEmpty {
                        Button("좌표 지우기", role: .destructive) { latitude = ""; longitude = "" }
                    }
                } header: { Text("자동 감지용 위치 (선택)") } footer: {
                    Text("이름만으로도 저장할 수 있어요. 좌표는 지도로 지정하거나 직접 입력해 주세요. 이 단계에서는 장소 검색을 제공하지 않아요.")
                }
                if let error { Section { Text(error).foregroundStyle(.red).accessibilityIdentifier("저장 오류") } }
            }
            .journalForm()
            .navigationBarTitleDisplayMode(.inline)
            .navigationTitle(place == nil ? "가게 추가" : "가게 수정")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { if changed { discard = true } else { dismiss() } } }
                ToolbarItem(placement: .confirmationAction) { Button("저장") { save() }.fontWeight(.semibold) }
            }
            .interactiveDismissDisabled(changed)
            .confirmationDialog("작성 중인 내용을 버릴까요?", isPresented: $discard, titleVisibility: .visible) { Button("변경 내용 버리기", role: .destructive) { dismiss() } }
            .sheet(isPresented: $selectingPoint) { CoordinatePicker(latitude: $latitude, longitude: $longitude) }
        }
    }
    private func save() {
        do {
            let place = try store.saveRestaurant(id: id, name: name, address: address, latitude: latitude, longitude: longitude)
            detection.refresh()
            onSaved?(place.id)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

struct CoordinatePicker: View {
    @Binding var latitude: String
    @Binding var longitude: String
    @Environment(\.dismiss) private var dismiss
    @State private var point: CLLocationCoordinate2D?
    @State private var camera: MapCameraPosition = .region(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 37.5665, longitude: 126.9780), span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)))
    var body: some View {
        NavigationStack {
            VStack {
                Text("지도를 움직인 뒤 가게 위치를 눌러 주세요.").font(.subheadline).padding(.horizontal)
                MapReader { proxy in
                    Map(position: $camera) {
                        if let point { Marker("선택한 가게", coordinate: point) }
                    }
                    .onTapGesture { position in point = proxy.convert(position, from: .local) }
                    .accessibilityLabel("가게 위치 선택 지도")
                }
                if let point { Text("위도 \(point.latitude, specifier: "%.5f") · 경도 \(point.longitude, specifier: "%.5f")").font(.caption) }
            }
            .navigationTitle("가게 위치")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("이 위치 사용") {
                        guard let point else { return }
                        latitude = String(point.latitude); longitude = String(point.longitude); dismiss()
                    }.disabled(point == nil)
                }
            }
            .onAppear {
                if let lat = Double(latitude), let lon = Double(longitude), CLLocationCoordinate2DIsValid(.init(latitude: lat, longitude: lon)) {
                    let location = CLLocationCoordinate2D(latitude: lat, longitude: lon)
                    point = location
                    camera = .region(MKCoordinateRegion(center: location, span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)))
                }
            }
        }
    }
}

struct VisitEditor: View {
    let visit: Visit?
    let candidate: VisitCandidate?
    var onSaved: (() -> Void)?
    @Environment(DiaryStore.self) private var store
    @Environment(GeofenceService.self) private var detection
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Restaurant.name) private var places: [Restaurant]
    @Query private var visits: [Visit]
    @State private var id: UUID
    @State private var restaurantID: UUID?
    @State private var visitedAt: Date
    @State private var memo: String
    @State private var addingRestaurant = false
    @State private var error: String?
    @State private var discard = false
    @State private var saving = false

    init(visit: Visit? = nil, restaurantID: UUID? = nil, candidate: VisitCandidate? = nil, onSaved: (() -> Void)? = nil) {
        self.visit = visit; self.candidate = candidate; self.onSaved = onSaved
        _id = State(initialValue: visit?.id ?? UUID())
        _restaurantID = State(initialValue: visit?.restaurantID ?? restaurantID ?? candidate?.proposedRestaurantID)
        _visitedAt = State(initialValue: visit?.visitedAt ?? candidate?.detectedAt ?? .now)
        _memo = State(initialValue: visit?.memo ?? "")
    }
    private var hasNearbyManualVisit: Bool {
        candidate != nil && visits.contains { $0.restaurantID == restaurantID && $0.source == "manual" && abs($0.visitedAt.timeIntervalSince(visitedAt)) < 2 * 3600 }
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label("한 끼의 기억을 남겨요", systemImage: "square.and.pencil")
                        .font(.headline).foregroundStyle(FoodLogStyle.forest)
                    Text("가게와 날짜는 필수, 나머지는 천천히 채워도 좋아요.").font(.subheadline).foregroundStyle(.secondary)
                }
                Section("어디에서 먹었나요?") {
                    Picker("가게", selection: $restaurantID) {
                        Text("가게 선택").tag(nil as UUID?)
                        ForEach(places) { place in Text(place.name + (place.address.isEmpty ? "" : " · " + place.address)).tag(Optional(place.id)) }
                    }
                    Button("새 가게 등록", systemImage: "plus") { addingRestaurant = true }
                    DatePicker("방문일", selection: $visitedAt, in: ...Date.now)
                }
                Section {
                    TextEditor(text: $memo).frame(minHeight: 140).accessibilityLabel("메모").accessibilityIdentifier("메모")
                    Text("\(memo.count) / 2,000자").font(.caption).foregroundStyle(.secondary)
                } header: { Text("남기고 싶은 기억 (선택)") }
                if let candidate {
                    Section {
                        Text(candidate.isSimulated ? "모의 감지로 만든 기록임을 표시해 저장해요." : "가게와 실제 방문일을 확인한 뒤 저장해 주세요. 다른 가게로 바꿀 수도 있어요.")
                        if hasNearbyManualVisit { Label("비슷한 시각에 직접 기록한 방문이 있어요. 중복인지 확인해 주세요.", systemImage: "exclamationmark.circle").foregroundStyle(.orange) }
                    }
                }
                if let error { Section { Text(error).foregroundStyle(.red).accessibilityIdentifier("저장 오류") } }
            }
            .journalForm()
            .navigationBarTitleDisplayMode(.inline)
            .navigationTitle(visit == nil ? "방문 기록 추가" : "기록 수정")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { discard = true } }
                ToolbarItem(placement: .confirmationAction) { Button("저장") { save() }.fontWeight(.semibold).disabled(saving || restaurantID == nil) }
            }
            .interactiveDismissDisabled()
            .confirmationDialog("작성 중인 내용을 버릴까요?", isPresented: $discard, titleVisibility: .visible) {
                Button("작성 내용 버리기", role: .destructive) { dismiss() }
            } message: { Text("방문 후보는 확인 대기에 그대로 남아요.") }
            .sheet(isPresented: $addingRestaurant) { RestaurantEditor(onSaved: { restaurantID = $0 }) }
        }
    }
    private func save() {
        guard !saving, let restaurantID else { return }
        saving = true
        do {
            if let candidate {
                _ = try store.confirm(candidateID: candidate.id, restaurantID: restaurantID, visitedAt: visitedAt, memo: memo)
                detection.cancelNotification(candidateID: candidate.id)
            } else {
                _ = try store.saveVisit(id: id, restaurantID: restaurantID, visitedAt: visitedAt, memo: memo)
            }
            dismiss()
            onSaved?()
        } catch { self.error = error.localizedDescription; saving = false }
    }
}
