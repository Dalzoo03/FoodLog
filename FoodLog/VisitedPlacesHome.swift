import SwiftUI
import SwiftData
import MapKit

struct VisitedPlacesHomeView: View {
    let pendingCount: Int
    let onOpenCandidates: () -> Void
    @Query private var restaurants: [Restaurant]
    @Query private var visits: [Visit]
    var body: some View {
        let visited = VisitedPlaceSummary.make(restaurants: restaurants, visits: visits)
        let places = MapPlace.make(restaurants: restaurants, visited: visited)
        VisitedPlacesContent(places: places, pinGroups: MapPinGroup.make(entries: places),
                             // Every visit, not just the latest: an older visit may supply the thumbnail.
                             photoReloadKey: visits.map { "\($0.id):\($0.updatedAt.timeIntervalSince1970)" },
                             pendingCount: pendingCount, onOpenCandidates: onOpenCandidates)
    }
}

// Camera and selection updates stay below the history query/projection boundary.
private struct VisitedPlacesContent: View {
    let places: [MapPlace]
    let pinGroups: [MapPinGroup]
    let photoReloadKey: [String]
    let pendingCount: Int
    let onOpenCandidates: () -> Void
    @Environment(DiaryStore.self) private var store
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var mode = HomeMode.map
    @State private var listQuery = ""
    @State private var listFilter = ListFilter.all
    @State private var listSort = ListSort.recent
    @State private var photoSummaries: [UUID: VisitPhotoSummary] = [:]
    @State private var camera: DiaryMapCamera = .automatic
    @State private var location = ForegroundMapLocation()
    @State private var selectedID: UUID?
    /// Places behind a tapped cluster marker; picking one hands off to the place sheet.
    @State private var clusterIDs: ClusterSelection?
    @State private var pendingSelection: UUID?
    /// Search-first add flow: search → (public pick | 직접 등록) → VisitEditor. One sheet at a time;
    /// the next step is queued and presented when the current sheet finishes dismissing.
    @State private var route: HomeAddRoute?
    @State private var nextRoute: HomeAddRoute?
    @State private var addError: String?
    @Environment(GeofenceService.self) private var detection
    @State private var initialized = false
    @State private var headerHeight: CGFloat = 150
    @State private var controlsHeight: CGFloat = 68

    private enum HomeMode { case map, list }
    private enum ListFilter: String, CaseIterable {
        case all = "전체"
        case visited = "방문한 곳"
        case saved = "저장한 곳"
    }
    private enum ListSort: String, CaseIterable {
        case recent = "최근 방문순"
        case mostVisited = "방문 많은 순"
        case name = "이름순"
    }
    private var mapped: [MapPlace] { pinGroups.flatMap(\.places) }
    private var unmappedCount: Int { places.count - mapped.count }
    private var selectedPlace: Binding<MapPlace?> {
        Binding(get: { places.first { $0.id == selectedID } }, set: { selectedID = $0?.id })
    }
    private var filteredListPlaces: [MapPlace] {
        let keyword = listQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = places.filter { place in
            switch listFilter {
            case .all: break
            case .visited: if place.visitCount == 0 { return false }
            case .saved: if place.visitCount > 0 { return false }
            }
            guard !keyword.isEmpty else { return true }
            return place.restaurant.name.localizedCaseInsensitiveContains(keyword)
                || place.restaurant.address.localizedCaseInsensitiveContains(keyword)
                || (place.latestVisit?.memo.localizedCaseInsensitiveContains(keyword) ?? false)
        }
        switch listSort {
        case .recent:
            return base
        case .mostVisited:
            return base.sorted { lhs, rhs in
                if lhs.visitCount != rhs.visitCount { return lhs.visitCount > rhs.visitCount }
                return lhs.restaurant.name.localizedStandardCompare(rhs.restaurant.name) == .orderedAscending
            }
        case .name:
            return base.sorted { lhs, rhs in
                lhs.restaurant.name.localizedStandardCompare(rhs.restaurant.name) == .orderedAscending
            }
        }
    }
    private var hasMapBanner: Bool {
        places.isEmpty || unmappedCount > 0 || location.message != nil
    }
    private var koreaOverview: DiaryMapCamera {
        .region(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 36.5, longitude: 127.8), span: MKCoordinateSpan(latitudeDelta: 6, longitudeDelta: 6)))
    }

    private var savedPlacesCamera: DiaryMapCamera {
        guard let region = VisitedPlaceSummary.mapRegion(coordinates: mapped.compactMap(\.coordinate)) else { return koreaOverview }
        return .region(region)
    }

    var body: some View {
        NavigationStack {
            Group {
                if mode == .map {
                    GeometryReader { proxy in
                        if textSize.isAccessibilitySize || verticalSizeClass == .compact || headerHeight > proxy.size.height * 0.4 {
                            VStack(spacing: 0) {
                                ScrollView { compactHeader.padding(16) }
                                    .frame(height: min(180, proxy.size.height * 0.35))
                                mapCanvas(topInset: 0).safeAreaInset(edge: .bottom, spacing: 0) { mapControls }
                            }
                        } else {
                            // Edge-to-edge: the map fills behind the status bar and tab bar; header and controls float
                            // above it inside the safe area. The map's content inset keeps pins clear of the header.
                            ZStack {
                                mapCanvas(topInset: proxy.safeAreaInsets.top + headerHeight,
                                          bottomInset: proxy.safeAreaInsets.bottom + controlsHeight).ignoresSafeArea()
                            }
                            .overlay(alignment: .top) { measuredHeader }
                            .safeAreaInset(edge: .bottom, spacing: 0) {
                                mapControls.background {
                                    GeometryReader { p in Color.clear.preference(key: MapControlsHeight.self, value: p.size.height) }
                                }
                            }
                        }
                    }
                    .onPreferenceChange(MapHeaderHeight.self) { headerHeight = $0 }
                    .onPreferenceChange(MapControlsHeight.self) { controlsHeight = $0 }
                } else {
                    VStack(spacing: 0) {
                        floatingHeader.padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 8)
                        placeList
                    }
                }
            }
            .background(FoodLogStyle.page)
            .toolbar(.hidden, for: .navigationBar)
            .alert("가게를 저장하지 못했어요", isPresented: Binding(get: { addError != nil }, set: { if !$0 { addError = nil } })) {
                Button("확인", role: .cancel) {}
            } message: { Text(addError ?? "") }
            .sheet(item: $route, onDismiss: {
                if let next = nextRoute { nextRoute = nil; route = next }
            }) { step in
                switch step {
                case .search:
                    PlaceSearchView(onUseOwnName: { nextRoute = .newPlace($0) }, onSelectPublicPlace: { place in
                        // Public-data picks only; NAVER results are never saved.
                        do {
                            let saved = try store.restaurantFromPublic(name: place.name, address: place.address,
                                                                       latitude: place.validCoordinate?.latitude, longitude: place.validCoordinate?.longitude)
                            detection.refresh()
                            nextRoute = .visit(saved.id)
                        } catch {
                            addError = "다시 시도하거나 직접 등록해 주세요. (\(error.localizedDescription))"
                        }
                    })
                case .newPlace(let name):
                    RestaurantEditor(name: name, onSaved: { nextRoute = .visit($0) })
                case .visit(let id):
                    VisitEditor(restaurantID: id)
                }
            }
            .sheet(item: $clusterIDs, onDismiss: {
                if let next = pendingSelection { pendingSelection = nil; selectedID = next }
            }) { selection in
                ClusterPlacesSheet(places: selection.ids.compactMap { id in places.first { $0.id == id } }) { id in
                    pendingSelection = id; clusterIDs = nil
                }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(FoodLogStyle.page)
            }
            .sheet(item: selectedPlace) { place in
                RestaurantMapSheet(restaurant: place.restaurant)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                    .presentationBackground(FoodLogStyle.page)
                    .presentationCornerRadius(28)
            }
            .onAppear {
                guard !initialized else { return }
                initialized = true
                camera = savedPlacesCamera
                // First launch: ask once (system prompt) so the map and nearest-first search work right away.
                // Denying keeps saved places, visits and manual entry fully usable.
                location.locate(requestPermission: location.authorization == .notDetermined)
            }
            .onChange(of: mapped.map(\.id)) { _, _ in
                if !camera.positionedByUser { camera = savedPlacesCamera }
            }
            .onChange(of: places.map { $0.restaurant.updatedAt }) { _, _ in
                if !camera.positionedByUser { camera = savedPlacesCamera }
            }
            .onChange(of: location.fixSequence) { _, _ in centerOnUser() }
            .onChange(of: scenePhase) { _, value in
                if value == .active { location.refreshAuthorization() }
                else if value == .background { location.cancel() }
            }
            .onDisappear { location.cancel() }
            .onChange(of: mode) { _, value in if value == .list { location.cancel() } }
        }
    }

    private var compactHeader: some View {
        VStack(spacing: 12) {
            HStack {
                Picker("보기 방식", selection: $mode) {
                    Text("지도").tag(HomeMode.map)
                    Text("리스트").tag(HomeMode.list)
                }.pickerStyle(.segmented).accessibilityIdentifier("지도 리스트 전환")
                Button { route = .search } label: {
                    Image(systemName: "plus").font(.body.weight(.semibold)).frame(width: 44, height: 44)
                }.accessibilityLabel("가게 검색·등록")
            }
            if pendingCount > 0 {
                Button(action: onOpenCandidates) {
                    Label("확인 대기 \(pendingCount)", systemImage: "tray.full").font(.caption.weight(.semibold))
                }.accessibilityIdentifier("대기 후보 보기")
            }
        }.foregroundStyle(FoodLogStyle.forest)
    }

    private var measuredHeader: some View {
        floatingHeader.padding(.horizontal, 12).padding(.top, 2).padding(.bottom, 8).background {
            GeometryReader { proxy in Color.clear.preference(key: MapHeaderHeight.self, value: proxy.size.height) }
        }
    }

    private var floatingHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            headerLayout {
                HStack(spacing: 6) {
                    Image(systemName: "fork.knife.circle.fill")
                        .font(.title3).foregroundStyle(FoodLogStyle.forest).accessibilityHidden(true)
                    Text("FoodLog").font(.headline).fontDesign(.serif).foregroundStyle(FoodLogStyle.ink)
                }.fixedSize().layoutPriority(1)
                if !textSize.isAccessibilitySize { Spacer(minLength: 8) }
                Picker("보기 방식", selection: $mode) {
                    Text("지도").tag(HomeMode.map)
                    Text("리스트").tag(HomeMode.list)
                }.pickerStyle(.segmented).frame(maxWidth: 150)
                    .accessibilityIdentifier("지도 리스트 전환")
                Button { route = .search } label: {
                    Image(systemName: "plus")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(FoodLogStyle.forest)
                        .frame(width: 36, height: 36)
                        .background(FoodLogStyle.sage.opacity(0.65), in: Circle())
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }.accessibilityLabel("가게 검색·등록")
            }
            .padding(.leading, 14).padding(.trailing, 4).padding(.vertical, 2)
            .floatingSurface(cornerRadius: 28)
            headerLayout {
                Text("내 가게 \(places.count)곳 · 방문 \(places.filter { $0.visitCount > 0 }.count)곳")
                    .font(.caption.weight(.medium)).foregroundStyle(FoodLogStyle.ink)
                if !textSize.isAccessibilitySize { Spacer() }
                if pendingCount > 0 {
                    Button(action: onOpenCandidates) {
                        JournalBadge(title: "확인 대기 \(pendingCount)", systemImage: "tray.full", pending: true)
                    }.accessibilityIdentifier("대기 후보 보기")
                }
            }.padding(.horizontal, 12).padding(.vertical, 4)
                .floatingSurface(cornerRadius: 16, outlined: false, fallbackOpacity: 0.96)
        }
        .glassGroup(spacing: 10)
    }

    private func mapCanvas(topInset: CGFloat, bottomInset: CGFloat = 0) -> some View {
        NaverDiaryMap(camera: $camera, groups: pinGroups, selectedRestaurantID: selectedID, topContentInset: topInset,
                      bottomContentInset: bottomInset,
                      userCoordinate: location.authorized ? location.coordinate : nil,
                      onSelect: { selectedID = $0 }, onSelectCluster: { clusterIDs = ClusterSelection(ids: $0) }, onUserMove: { location.cancel() })
    }

    private var mapControls: some View {
            VStack(alignment: .leading, spacing: 10) {
                if hasMapBanner {
                    VStack(alignment: .leading, spacing: 8) {
                        if places.isEmpty {
                            Text("아직 기록한 맛집이 없어요")
                                .font(.headline).foregroundStyle(FoodLogStyle.ink)
                            Text("가게를 등록하고 위치를 정하면 지도에서 볼 수 있어요. 다녀온 뒤 방문 기록을 남겨 보세요.")
                                .font(.caption).foregroundStyle(.secondary)
                        } else if unmappedCount > 0 {
                            Button { mode = .list } label: {
                                Label("위치 없는 \(unmappedCount)곳 · 리스트에서 보기", systemImage: "mappin.slash")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(FoodLogStyle.forest)
                            }.accessibilityIdentifier("위치 없는 가게 보기")
                        }
                        if let message = location.message {
                            Text(message)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier("지도 위치 안내")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(FoodLogStyle.card, in: RoundedRectangle(cornerRadius: 18))
                    .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(FoodLogStyle.border, lineWidth: 1) }
                    .shadow(color: .black.opacity(0.08), radius: 10, y: 3)
                }
                HStack(spacing: 12) {
                    Button { location.locate(requestPermission: true) } label: {
                        Image(systemName: location.isLoading ? "hourglass" : "location.fill")
                            .foregroundStyle(FoodLogStyle.forest)
                            .frame(width: 44, height: 44)
                    }
                    .floatingCircle()
                    .disabled(location.isLoading)
                    .accessibilityLabel("현재 위치").accessibilityIdentifier("현재 위치")

                    Button { location.cancel(); camera = savedPlacesCamera } label: {
                        Image(systemName: "viewfinder")
                            .foregroundStyle(mapped.isEmpty ? Color.secondary : FoodLogStyle.forest)
                            .frame(width: 44, height: 44)
                    }
                    .floatingCircle()
                    .disabled(mapped.isEmpty)
                    .accessibilityLabel("전체 가게")

                    Spacer(minLength: 0)
                    newVisitButton
                }
                .font(.subheadline.weight(.medium))
                .glassGroup(spacing: 12)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
    }

    @ViewBuilder private var newVisitButton: some View {
        if #available(iOS 26, *) {
            Button { route = .search } label: {
                Label("방문 기록", systemImage: "plus").font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 4).frame(minHeight: 36)
            }
            .buttonStyle(.glassProminent)
            .tint(FoodLogStyle.accent)
            .accessibilityLabel("방문 기록 추가")
        } else {
            Button { route = .search } label: {
                Label("방문 기록", systemImage: "plus").font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16).frame(minHeight: 44)
                    .foregroundStyle(.white).background(FoodLogStyle.accent, in: Capsule())
            }
            .shadow(color: .black.opacity(0.16), radius: 8, y: 3)
            .accessibilityLabel("방문 기록 추가")
        }
    }

    private var placeList: some View {
        let listPlaces = filteredListPlaces
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                if !places.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        JournalSearchField(placeholder: "가게 이름·주소·메모 검색", text: $listQuery, identifier: "내 기록 검색")
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(ListFilter.allCases, id: \.self) { filter in
                                    JournalChip(title: filter.rawValue, selected: listFilter == filter) {
                                        listFilter = filter
                                    }
                                }
                                Menu {
                                    ForEach(ListSort.allCases, id: \.self) { sort in
                                        Button {
                                            listSort = sort
                                        } label: {
                                            if listSort == sort {
                                                Label(sort.rawValue, systemImage: "checkmark")
                                            } else {
                                                Text(sort.rawValue)
                                            }
                                        }
                                    }
                                } label: {
                                    Label(listSort.rawValue, systemImage: "arrow.up.arrow.down")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(FoodLogStyle.forest)
                                        .padding(.horizontal, 12)
                                        .frame(minHeight: 36)
                                        .background(FoodLogStyle.sage.opacity(0.7), in: Capsule())
                                }
                                .accessibilityLabel("정렬 방식")
                            }
                        }
                    }
                }
                JournalSectionHeading(title: "다녀온 곳과 저장한 가게", detail: listSort.rawValue)
                if places.isEmpty {
                    JournalEmptyView(title: "기억하고 싶은 가게부터", message: "검색으로 가게를 확인하고 나만의 기록을 남겨 보세요.", systemImage: "map")
                } else if listPlaces.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        JournalEmptyView(title: "조건에 맞는 가게가 없어요", message: "검색어나 필터를 바꾸면 저장한 가게를 다시 볼 수 있어요.", systemImage: "magnifyingglass")
                        Button("검색·필터 초기화") {
                            listQuery = ""
                            listFilter = .all
                            listSort = .recent
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FoodLogStyle.forest)
                        .frame(minHeight: 44)
                    }
                }
                ForEach(listPlaces) { place in
                    Button { selectedID = place.id } label: {
                        if let photoSummary = photoSummaries[place.id] {
                            magazineCard(place, photo: photoSummary)
                        } else {
                            compactCard(place)
                        }
                    }.buttonStyle(.plain).accessibilityIdentifier("방문한 가게 \(place.restaurant.name)")
                }
            }.frame(maxWidth: 720).padding(20).frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            HStack { Spacer(); newVisitButton }.padding(.horizontal, 20).padding(.vertical, 8)
                .background(FoodLogStyle.page.opacity(0.96))
        }
        .task(id: photoReloadKey) {
            // Keyed by restaurant: newest visit with photos wins, falling back to older visits.
            var loaded: [UUID: VisitPhotoSummary] = [:]
            let byRestaurant = Dictionary(grouping: (try? store.visits()) ?? [], by: \.restaurantID)
            for place in places where place.latestVisit != nil {
                guard let pick = RepresentativePhoto.pick(visits: byRestaurant[place.id] ?? [],
                                                          photos: { (try? store.photos(for: $0)) ?? [] }),
                      let image = await VisitPhotoDecoder.image(id: pick.photo.id, data: pick.photo.data, maxPixel: 900) else { continue }
                if Task.isCancelled { return }
                loaded[place.id] = VisitPhotoSummary(image: image, count: pick.count)
            }
            photoSummaries = loaded
        }
        .accessibilityIdentifier("방문한 가게 리스트")
    }

    private func visitCountText(_ place: MapPlace) -> String {
        place.visitCount == 0 ? "저장한 가게" : "\(place.visitCount)회 방문"
    }
    @ViewBuilder private func statusBadges(_ place: MapPlace) -> some View {
        if place.coordinate == nil || place.includesSimulation {
            headerLayout {
                if place.coordinate == nil { JournalBadge(title: "지도 위치 없음", systemImage: "mappin.slash", pending: true) }
                if place.includesSimulation { JournalBadge(title: "모의 기록 포함", systemImage: "testtube.2", pending: true) }
            }
        }
    }
    // Magazine card: full-bleed food photo, visit-count badge, date stamp, serif name below.
    private func magazineCard(_ place: MapPlace, photo: VisitPhotoSummary) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: 200)
                .overlay { Image(uiImage: photo.image).resizable().scaledToFill().saturation(1.12).contrast(1.04).accessibilityHidden(true) }
                .clipped()
                .overlay(alignment: .topTrailing) {
                    Text(visitCountText(place)).font(.caption.weight(.semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(FoodLogStyle.accent, in: Capsule()).padding(12)
                }
                .overlay(alignment: .bottomLeading) {
                    if let latest = place.latestVisit {
                        Text(latest.formatted(.dateTime.month(.abbreviated).day()))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(FoodLogStyle.forest)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(FoodLogStyle.card, in: RoundedRectangle(cornerRadius: 8))
                            .rotationEffect(.degrees(-3))
                            .padding(12)
                    }
                }
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(place.restaurant.name).font(.title3.weight(.bold)).foregroundStyle(FoodLogStyle.ink)
                    if !place.restaurant.address.isEmpty { Text(place.restaurant.address).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                }
                if let latest = place.latestVisit { VisitDetailChips(companions: latest.companions, menu: latest.menu) }
                if let latest = place.latestVisit, !latest.memo.isEmpty {
                    Text(latest.memo).font(.subheadline).foregroundStyle(FoodLogStyle.ink.opacity(0.85))
                        .lineSpacing(3).lineLimit(3)
                }
                statusBadges(place)
            }
            .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 20).frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(FoodLogStyle.card)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(FoodLogStyle.border, lineWidth: 1) }
        .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
        .accessibilityElement(children: .combine)
    }
    // Compact white card for places without photos: no empty placeholder.
    private func compactCard(_ place: MapPlace) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            headerLayout {
                Text(place.restaurant.name).font(.title3.weight(.semibold)).foregroundStyle(FoodLogStyle.ink)
                if !textSize.isAccessibilitySize { Spacer() }
                Text(visitCountText(place)).font(.caption.weight(.semibold)).foregroundStyle(FoodLogStyle.accent)
            }
            if !place.restaurant.address.isEmpty { Text(place.restaurant.address).font(.caption).foregroundStyle(.secondary) }
            if let latest = place.latestVisit {
                Text(latest.formatted(.dateTime.year().month(.abbreviated).day().hour().minute())).font(.caption).foregroundStyle(.secondary)
                if !latest.memo.isEmpty { Text(latest.memo).font(.subheadline).foregroundStyle(FoodLogStyle.ink).lineLimit(3) }
                VisitDetailChips(companions: latest.companions, menu: latest.menu)
            } else { Text("아직 방문 기록이 없어요").font(.caption).foregroundStyle(.secondary) }
            statusBadges(place)
        }
        .editorialCard(padding: 20)
    }

    private var headerLayout: AnyLayout {
        textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
    }
    private func centerOnUser() {
        guard let coordinate = location.coordinate else { return }
        camera = .region(MKCoordinateRegion(center: coordinate, span: MKCoordinateSpan(latitudeDelta: 0.015, longitudeDelta: 0.015)))
    }
}

private struct RestaurantMapSheet: View {
    let restaurant: Restaurant
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            RestaurantDetailView(place: restaurant)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("닫기") { dismiss() }.accessibilityIdentifier("가게 상세 닫기")
                    }
                }
        }
    }
}

struct ClusterSelection: Identifiable {
    let ids: [UUID]
    var id: String { ids.map(\.uuidString).joined(separator: ",") }
}

/// Places merged under one map marker: name, address, visit count and a representative food photo.
private struct ClusterPlacesSheet: View {
    let places: [MapPlace]
    let onPick: (UUID) -> Void
    @Environment(DiaryStore.self) private var store
    @State private var thumbnails: [UUID: VisitPhotoSummary] = [:]
    var body: some View {
        NavigationStack {
            BrandPage {
                ForEach(places) { place in
                    Button { onPick(place.id) } label: {
                        HStack(spacing: 14) {
                            PlaceThumbnail(summary: thumbnails[place.id], visited: place.visitCount > 0)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(place.restaurant.name).font(.headline).foregroundStyle(FoodLogStyle.ink)
                                if !place.restaurant.address.isEmpty {
                                    Text(place.restaurant.address).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                                Text(place.visitCount == 0 ? "저장한 가게" : "\(place.visitCount)회 방문")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(place.visitCount == 0 ? Color.secondary : FoodLogStyle.accent)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                        }.editorialCard(padding: 14)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("묶음 가게 \(place.restaurant.name)")
                }
            }
            .navigationTitle("이 근처 가게 \(places.count)곳").navigationBarTitleDisplayMode(.inline)
        }
        .task {
            var loaded: [UUID: VisitPhotoSummary] = [:]
            let byRestaurant = Dictionary(grouping: (try? store.visits()) ?? [], by: \.restaurantID)
            for place in places {
                guard let pick = RepresentativePhoto.pick(visits: byRestaurant[place.id] ?? [], photos: { (try? store.photos(for: $0)) ?? [] }),
                      let image = await VisitPhotoDecoder.image(id: pick.photo.id, data: pick.photo.data, maxPixel: 240) else { continue }
                loaded[place.id] = VisitPhotoSummary(image: image, count: pick.count)
            }
            thumbnails = loaded
        }
    }
}

private struct MapControlsHeight: PreferenceKey {
    static var defaultValue: CGFloat { 0 }
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

private struct MapHeaderHeight: PreferenceKey {
    static var defaultValue: CGFloat { 0 }
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

// Liquid Glass on iOS 26+, the cream Editorial Journal surface on earlier systems.
private extension View {
    @ViewBuilder func floatingSurface(cornerRadius: CGFloat, outlined: Bool = true, fallbackOpacity: Double = 1) -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            background(FoodLogStyle.page.opacity(fallbackOpacity), in: RoundedRectangle(cornerRadius: cornerRadius))
                .overlay {
                    if outlined { RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(FoodLogStyle.sage, lineWidth: 1) }
                }
                .shadow(color: .black.opacity(outlined ? 0.08 : 0), radius: 12, y: 4)
        }
    }

    @ViewBuilder func floatingCircle() -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular.interactive(), in: .circle)
        } else {
            background(FoodLogStyle.page, in: Circle())
                .overlay { Circle().strokeBorder(FoodLogStyle.sage, lineWidth: 1) }
                .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
        }
    }

    @ViewBuilder func glassGroup(spacing: CGFloat) -> some View {
        if #available(iOS 26, *) {
            GlassEffectContainer(spacing: spacing) { self }
        } else {
            self
        }
    }
}

enum HomeAddRoute: Identifiable, Equatable {
    case search, newPlace(String), visit(UUID)
    var id: String {
        switch self {
        case .search: "search"
        case .newPlace(let name): "new-" + name
        case .visit(let id): "visit-" + id.uuidString
        }
    }
}
