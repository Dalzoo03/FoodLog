import SwiftUI
import PhotosUI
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
    @State private var searching = false
    @State private var error: String?
    @State private var discard = false

    init(place: Restaurant? = nil, name: String = "", onSaved: ((UUID) -> Void)? = nil) {
        self.place = place; self.onSaved = onSaved
        _id = State(initialValue: place?.id ?? UUID())
        _name = State(initialValue: place?.name ?? name)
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
                Section {
                    Button("네이버 음식점 검색", systemImage: "magnifyingglass") { searching = true }
                } footer: { Text("가게 정보는 검색으로 확인하고 내 기록의 이름·위치는 직접 정해요.") }
                Section("내 기록의 가게") {
                    TextField("가게 이름", text: $name).accessibilityIdentifier("가게 이름")
                    TextField("주소 또는 지점 (선택)", text: $address)
                }
                Section {
                    Button("지도에서 위치 지정", systemImage: "map") { selectingPoint = true }
                    if !latitude.isEmpty && !longitude.isEmpty {
                        Label("지도에 표시할 위치가 있어요", systemImage: "mappin.circle.fill")
                            .font(.subheadline).foregroundStyle(FoodLogStyle.forest)
                    }
                    DisclosureGroup("좌표 직접 입력") {
                        TextField("위도", text: $latitude).keyboardType(.numbersAndPunctuation).accessibilityIdentifier("위도")
                        TextField("경도", text: $longitude).keyboardType(.numbersAndPunctuation).accessibilityIdentifier("경도")
                    }
                    if !latitude.isEmpty || !longitude.isEmpty {
                        Button("좌표 지우기", role: .destructive) { latitude = ""; longitude = "" }
                    }
                } header: { Text("지도에 표시할 위치 (선택)") } footer: {
                    Text("지도로 위치를 선택하면 방문 기록을 핀으로 모아볼 수 있어요. 위치는 나중에 추가해도 괜찮아요.")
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
            .sheet(isPresented: $searching) { PlaceSearchView(query: name, onUseOwnName: { name = $0 }, onSelectPublicPlace: { place in
                // Only public-data records prefill the form; NAVER results are never copied.
                name = place.name
                address = place.address ?? ""
                latitude = place.validCoordinate.map { String($0.latitude) } ?? ""
                longitude = place.validCoordinate.map { String($0.longitude) } ?? ""
            }) }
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
    @State private var location = ForegroundMapLocation()
    @State private var camera: DiaryMapCamera = .region(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 37.5665, longitude: 126.9780), span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)))
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "hand.tap")
                        .foregroundStyle(FoodLogStyle.forest)
                        .accessibilityHidden(true)
                    Text("지도를 움직인 뒤 가게 위치를 눌러 주세요.")
                        .font(.subheadline)
                        .foregroundStyle(FoodLogStyle.ink)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(FoodLogStyle.paper)

                ZStack(alignment: .bottomTrailing) {
                    NaverDiaryMap(
                        camera: $camera,
                        userCoordinate: location.authorized ? location.coordinate : nil,
                        selectedPoint: point,
                        onTap: { point = $0 },
                        onUserMove: { location.cancel() }
                    )
                    .accessibilityLabel("가게 위치 선택 지도")

                    Button { location.locate(requestPermission: true) } label: {
                        Image(systemName: location.isLoading ? "hourglass" : "location.fill")
                            .foregroundStyle(FoodLogStyle.forest)
                            .frame(width: 44, height: 44)
                    }
                    .background(FoodLogStyle.page, in: Circle())
                    .overlay { Circle().strokeBorder(FoodLogStyle.sage, lineWidth: 1) }
                    .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
                    .disabled(location.isLoading)
                    .padding(16)
                    .accessibilityLabel("현재 위치로 이동")
                }

                VStack(alignment: .leading, spacing: 6) {
                    if let point {
                        Label(
                            String(format: "선택한 위치 · 위도 %.5f · 경도 %.5f", point.latitude, point.longitude),
                            systemImage: "mappin.circle.fill"
                        )
                        .font(.caption.weight(.medium))
                        .foregroundStyle(FoodLogStyle.forest)
                    } else {
                        Text("지도를 탭하면 핀이 놓여요.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let message = location.message {
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(FoodLogStyle.paper)
            }
            .background(FoodLogStyle.page)
            .navigationTitle("가게 위치").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("이 위치 사용") {
                        guard let point else { return }
                        latitude = String(point.latitude); longitude = String(point.longitude); dismiss()
                    }.fontWeight(.semibold).disabled(point == nil)
                }
            }
            .onAppear {
                if let lat = Double(latitude), let lon = Double(longitude), CLLocationCoordinate2DIsValid(.init(latitude: lat, longitude: lon)) {
                    let location = CLLocationCoordinate2D(latitude: lat, longitude: lon)
                    point = location
                    camera = .region(MKCoordinateRegion(center: location, span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)))
                } else {
                    location.locate(requestPermission: false)
                }
            }
            .onChange(of: location.fixSequence) { _, _ in
                guard let coordinate = location.coordinate else { return }
                camera = .region(MKCoordinateRegion(center: coordinate, span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)))
            }
            .onDisappear { location.cancel() }
        }
    }
}

struct VisitEditor: View {
    let visit: Visit?
    let candidate: VisitCandidate?
    let pickRestaurantImmediately: Bool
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
    @State private var companions: String
    @State private var menu: String
    @State private var searchingPlace = false
    @State private var ownNameAfterSearch: String?
    @State private var newRestaurantName = ""
    @State private var initialRestaurantID: UUID?
    @State private var initialVisitedAt: Date
    @State private var initialMemo: String
    @State private var initialPhotoIDs: [UUID] = []
    @State private var pickingRestaurant = false
    @State private var didAutoOpenPicker = false
    @State private var addingRestaurant = false
    @State private var error: String?
    @State private var discard = false
    @State private var saving = false
    @State private var photos: [VisitPhotoDraft] = []
    @State private var selectedPhotos: [PhotosPickerItem] = []
    @State private var importingPhotos = false
    @State private var photoRevision = 0
    @State private var photosLoaded = false

    init(visit: Visit? = nil, restaurantID: UUID? = nil, candidate: VisitCandidate? = nil, pickRestaurantImmediately: Bool = false, onSaved: (() -> Void)? = nil) {
        self.visit = visit; self.candidate = candidate; self.pickRestaurantImmediately = pickRestaurantImmediately; self.onSaved = onSaved
        let startRestaurantID = visit?.restaurantID ?? restaurantID ?? candidate?.proposedRestaurantID
        let startVisitedAt = visit?.visitedAt ?? candidate?.detectedAt ?? .now
        let startMemo = visit?.memo ?? ""
        _id = State(initialValue: visit?.id ?? UUID())
        _restaurantID = State(initialValue: startRestaurantID)
        _visitedAt = State(initialValue: startVisitedAt)
        _memo = State(initialValue: startMemo)
        _companions = State(initialValue: visit?.companions ?? "")
        _menu = State(initialValue: visit?.menu ?? "")
        _initialRestaurantID = State(initialValue: startRestaurantID)
        _initialVisitedAt = State(initialValue: startVisitedAt)
        _initialMemo = State(initialValue: startMemo)
    }
    private var selectedRestaurant: Restaurant? {
        guard let restaurantID else { return nil }
        return places.first(where: { $0.id == restaurantID })
    }
    private var changed: Bool {
        restaurantID != initialRestaurantID
            || abs(visitedAt.timeIntervalSince(initialVisitedAt)) > 1
            || memo != initialMemo
            || companions != (visit?.companions ?? "") || menu != (visit?.menu ?? "")
            || photos.map(\.id) != initialPhotoIDs
            || importingPhotos
    }
    private var hasNearbyManualVisit: Bool {
        candidate != nil && visits.contains { $0.restaurantID == restaurantID && $0.source == "manual" && abs($0.visitedAt.timeIntervalSince(visitedAt)) < 2 * 3600 }
    }
    var body: some View {
        let photoCount = photos.count
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("한 끼의 기억을 남겨요").font(.title2.weight(.semibold)).fontDesign(.serif).foregroundStyle(FoodLogStyle.ink)
                        Text("가게와 날짜는 필수, 나머지는 천천히 채워도 좋아요.").font(.subheadline).foregroundStyle(.secondary)
                    }
                    if let candidate {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(candidate.isSimulated ? "모의 감지로 만든 기록임을 표시해 저장해요." : "가게와 실제 방문일을 확인한 뒤 저장해 주세요. 다른 가게로 바꿀 수도 있어요.")
                                .font(.subheadline).foregroundStyle(.secondary)
                            if hasNearbyManualVisit { Label("비슷한 시각에 직접 기록한 방문이 있어요. 중복인지 확인해 주세요.", systemImage: "exclamationmark.circle").foregroundStyle(.orange) }
                        }.editorialCard()
                    }

                    // Photo strip first: attached thumbnails followed by a dashed "+ 사진 추가" card.
                    VStack(alignment: .leading, spacing: 8) {
                        Text("음식 사진 \(photos.count) / 4장").font(.headline).fontDesign(.serif).foregroundStyle(FoodLogStyle.ink)
                        VisitPhotoStrip(photos: photos, onRemove: { id in photos.removeAll { $0.id == id } }, onCrop: { id, data in
                            if let index = photos.firstIndex(where: { $0.id == id }) { photos[index] = VisitPhotoDraft(id: UUID(), data: data) }
                        }, trailing: AnyView(
                            PhotosPicker(selection: $selectedPhotos, maxSelectionCount: max(1, VisitPhotoImport.limit - photoCount), matching: .images) {
                                // Captured value, not `photos`: the label closure is nonisolated.
                                VStack(spacing: 6) {
                                    Image(systemName: "plus").font(.title3.weight(.semibold))
                                    Text("사진 추가").font(.caption.weight(.semibold))
                                    Text("\(photoCount) / 4").font(.caption2).foregroundStyle(.secondary)
                                }
                                .foregroundStyle(FoodLogStyle.forest)
                                .frame(width: 96, height: 96)
                                .background(FoodLogStyle.paper, in: RoundedRectangle(cornerRadius: 16))
                                .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(FoodLogStyle.forest.opacity(0.35), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])) }
                            }
                            .disabled(photos.count >= VisitPhotoImport.limit || importingPhotos || !photosLoaded)
                            .accessibilityIdentifier("방문 사진 추가")
                        ))
                        if importingPhotos { ProgressView("사진을 준비하고 있어요") }
                        Text("선택한 사진은 용량을 줄여 이 기기에 저장해요. 촬영 위치 정보는 저장하지 않아요.")
                            .font(.caption).foregroundStyle(.secondary)
                    }

                    Text("어디에서 먹었나요?").font(.headline).fontDesign(.serif).foregroundStyle(FoodLogStyle.ink)
                    Button { pickingRestaurant = true } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("가게").font(.caption).foregroundStyle(.secondary)
                                if let selectedRestaurant {
                                    Text(selectedRestaurant.name).font(.body.weight(.medium)).fontDesign(.serif).foregroundStyle(FoodLogStyle.ink)
                                    if !selectedRestaurant.address.isEmpty {
                                        Text(selectedRestaurant.address).font(.caption).foregroundStyle(.secondary)
                                    }
                                } else {
                                    Text("가게를 선택해 주세요").font(.body).foregroundStyle(FoodLogStyle.forest)
                                }
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                        }.editorialCard()
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("가게 선택")
                    HStack(spacing: 16) {
                        Button { searchingPlace = true } label: {
                            Label("음식점 검색", systemImage: "magnifyingglass").font(.subheadline.weight(.semibold)).foregroundStyle(FoodLogStyle.forest)
                        }
                        .accessibilityIdentifier("방문 기록 음식점 검색")
                        Button { newRestaurantName = ""; addingRestaurant = true } label: {
                            Label("새 가게 등록", systemImage: "plus").font(.subheadline.weight(.semibold)).foregroundStyle(FoodLogStyle.forest)
                        }
                    }
                    .frame(minHeight: 44)
                    DatePicker("방문일", selection: $visitedAt, in: ...Date.now)
                        .environment(\.timeZone, visit?.recordedTimeZone ?? .current)
                        .editorialCard()

                    VisitDetailField(title: "누구랑", systemImage: "person.2", placeholder: "예: 엄마, 회사 동료", text: $companions)
                    VisitDetailField(title: "먹은 메뉴", systemImage: "fork.knife", placeholder: "예: 평양냉면, 수육", text: $menu)

                    Text("남기고 싶은 기억 (선택)").font(.headline).fontDesign(.serif).foregroundStyle(FoodLogStyle.ink)
                    VStack(alignment: .trailing, spacing: 6) {
                        TextEditor(text: $memo).frame(minHeight: 140).scrollContentBackground(.hidden)
                            .accessibilityLabel("메모").accessibilityIdentifier("메모")
                        Text("\(memo.count) / 2,000자").font(.caption).foregroundStyle(memo.count > 2000 ? Color.red : Color.secondary)
                    }.editorialCard(padding: 14)
                    if let error { Text(error).foregroundStyle(.red).accessibilityIdentifier("저장 오류") }

                    Button { save() } label: {
                        Text("기록 저장").font(.headline).foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(FoodLogStyle.action, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                    .disabled(saving || restaurantID == nil || importingPhotos || !photosLoaded)
                    .opacity(saving || restaurantID == nil || importingPhotos || !photosLoaded ? 0.45 : 1)
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(FoodLogStyle.page)
            .navigationBarTitleDisplayMode(.inline)
            .navigationTitle(visit == nil ? "방문 기록 추가" : "기록 수정")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") {
                        if changed { discard = true } else { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장") { save() }
                        .fontWeight(.semibold)
                        .disabled(saving || restaurantID == nil || importingPhotos || !photosLoaded)
                }
            }
            .interactiveDismissDisabled(changed)
            .confirmationDialog("작성 중인 내용을 버릴까요?", isPresented: $discard, titleVisibility: .visible) {
                Button("작성 내용 버리기", role: .destructive) { dismiss() }
            } message: {
                Text(candidate == nil ? "저장하지 않은 내용은 복구되지 않아요." : "방문 후보는 확인 대기에 그대로 남아요.")
            }
            .onAppear {
                if !photosLoaded {
                    do {
                        let loaded = try visit.map { try store.photos(for: $0.id).map { VisitPhotoDraft(id: $0.id, data: $0.data) } } ?? []
                        photos = loaded
                        initialPhotoIDs = loaded.map(\.id)
                        photosLoaded = true
                    } catch { self.error = "기존 사진을 불러오지 못했어요. 취소 후 다시 열어 주세요." }
                }
                if pickRestaurantImmediately && !didAutoOpenPicker {
                    didAutoOpenPicker = true
                    pickingRestaurant = true
                }
            }
            .onChange(of: selectedPhotos) { _, items in
                if !items.isEmpty { importingPhotos = true; photoRevision += 1 }
            }
            .task(id: photoRevision) {
                guard photoRevision > 0, !selectedPhotos.isEmpty else { return }
                let items = selectedPhotos
                error = nil
                defer { importingPhotos = false }
                var imported: [VisitPhotoDraft] = []
                var failed = false
                for item in items.prefix(VisitPhotoImport.limit - photos.count) {
                    do {
                        guard let data = try await item.loadTransferable(type: Data.self) else { throw DiaryError.invalid("사진을 불러오지 못했어요.") }
                        let compressed = try await Task.detached(priority: .userInitiated) { try VisitPhotoImport.compress(data) }.value
                        try Task.checkCancellation()
                        imported.append(VisitPhotoDraft(id: UUID(), data: compressed))
                    } catch {
                        guard !Task.isCancelled else { return }
                        failed = true
                    }
                }
                guard !Task.isCancelled else { return }
                photos.append(contentsOf: imported)
                selectedPhotos = []
                if failed { error = "일부 사진을 불러오지 못했어요. 30MB 이하의 다른 사진을 선택해 주세요." }
            }
            .sheet(isPresented: $pickingRestaurant) {
                RestaurantPickerSheet(places: places, selectedID: $restaurantID, onCreateNew: {
                    pickingRestaurant = false
                    addingRestaurant = true
                })
            }
            .sheet(isPresented: $addingRestaurant) { RestaurantEditor(name: newRestaurantName, onSaved: { restaurantID = $0 }) }
            .sheet(isPresented: $searchingPlace, onDismiss: {
                // "직접 등록하기": continue in RestaurantEditor once the search sheet is gone, then return here.
                if let name = ownNameAfterSearch { ownNameAfterSearch = nil; newRestaurantName = name; addingRestaurant = true }
            }) {
                PlaceSearchView(query: selectedRestaurant?.name ?? "", onUseOwnName: { ownNameAfterSearch = $0 }, onSelectPublicPlace: { place in
                    // Only the public-data record is saved; NAVER results never become restaurants.
                    do {
                        let saved = try store.restaurantFromPublic(name: place.name, address: place.address,
                                                                   latitude: place.validCoordinate?.latitude, longitude: place.validCoordinate?.longitude)
                        detection.refresh()
                        restaurantID = saved.id
                    } catch { self.error = error.localizedDescription }
                })
            }
        }
    }
    private func save() {
        guard !saving, let restaurantID else { return }
        saving = true
        do {
            if let candidate {
                _ = try store.confirm(candidateID: candidate.id, restaurantID: restaurantID, visitedAt: visitedAt, memo: memo, photos: photos,
                                     companions: companions, menu: menu)
                detection.cancelNotification(candidateID: candidate.id)
            } else {
                _ = try store.saveVisit(id: id, restaurantID: restaurantID, visitedAt: visitedAt, memo: memo, photos: photos,
                                        companions: companions, menu: menu)
            }
            dismiss()
            onSaved?()
        } catch { self.error = error.localizedDescription; saving = false }
    }
}

/// Rounded single-line input card used for 누구랑 / 먹은 메뉴.
private struct VisitDetailField: View {
    let title: String
    let systemImage: String
    let placeholder: String
    @Binding var text: String
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage).font(.body.weight(.semibold)).foregroundStyle(FoodLogStyle.forest)
                .frame(width: 32, height: 32).background(FoodLogStyle.forest.opacity(0.1), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                TextField(placeholder, text: $text).font(.body).foregroundStyle(FoodLogStyle.ink)
                    .submitLabel(.done)
                    .onChange(of: text) { _, value in if value.count > 200 { text = String(value.prefix(200)) } }
                    .accessibilityLabel(title).accessibilityIdentifier(title)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(FoodLogStyle.paper, in: RoundedRectangle(cornerRadius: 18))
        .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(FoodLogStyle.forest.opacity(0.12)) }
    }
}

/// "누구랑 · 메뉴" chips, shown only for fields the user filled in.
struct VisitDetailChips: View {
    let companions: String
    let menu: String
    var body: some View {
        if !companions.isEmpty || !menu.isEmpty {
            HStack(spacing: 6) {
                if !companions.isEmpty { chip(companions, "person.2.fill", label: "함께한 사람") }
                if !menu.isEmpty { chip(menu, "fork.knife", label: "먹은 메뉴") }
            }
        }
    }
    private func chip(_ text: String, _ icon: String, label: String) -> some View {
        Label(text, systemImage: icon).font(.caption.weight(.medium)).lineLimit(1)
            .foregroundStyle(FoodLogStyle.forest)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(FoodLogStyle.forest.opacity(0.08), in: Capsule())
            .accessibilityLabel("\(label): \(text)")
    }
}

private struct RestaurantPickerSheet: View {
    let places: [Restaurant]
    @Binding var selectedID: UUID?
    let onCreateNew: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var filtered: [Restaurant] {
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return places }
        return places.filter {
            $0.name.localizedCaseInsensitiveContains(keyword)
                || $0.address.localizedCaseInsensitiveContains(keyword)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                JournalSearchField(placeholder: "저장한 가게 이름·주소 검색", text: $query, identifier: "가게 선택 검색")
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 8)
                List {
                    Section {
                        Button("새 가게 등록", systemImage: "plus.circle.fill") { onCreateNew() }
                            .foregroundStyle(FoodLogStyle.forest)
                    }
                    Section("저장한 가게 (\(filtered.count)곳)") {
                        if filtered.isEmpty {
                            Text(places.isEmpty ? "등록된 가게가 없어요. 위 버튼으로 새 가게를 추가해 보세요." : "검색어와 일치하는 가게가 없어요.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(filtered) { place in
                                Button {
                                    selectedID = place.id
                                    dismiss()
                                } label: {
                                    HStack(spacing: 12) {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(place.name)
                                                .font(.body.weight(.medium))
                                                .foregroundStyle(FoodLogStyle.ink)
                                            if !place.address.isEmpty {
                                                Text(place.address)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        Spacer()
                                        if place.id == selectedID {
                                            Image(systemName: "checkmark")
                                                .font(.body.weight(.semibold))
                                                .foregroundStyle(FoodLogStyle.forest)
                                        }
                                    }
                                    .padding(.vertical, 2)
                                }
                            }
                        }
                    }
                }
                .journalForm()
            }
            .background(FoodLogStyle.page)
            .navigationTitle("가게 선택").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } }
            }
        }
    }
}
