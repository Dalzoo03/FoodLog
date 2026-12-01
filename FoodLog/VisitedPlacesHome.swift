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
                             pendingCount: pendingCount, onOpenCandidates: onOpenCandidates)
    }
}

// Camera and selection updates stay below the history query/projection boundary.
private struct VisitedPlacesContent: View {
    let places: [MapPlace]
    let pinGroups: [MapPinGroup]
    let pendingCount: Int
    let onOpenCandidates: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var mode = HomeMode.map
    @State private var camera: DiaryMapCamera = .automatic
    @State private var location = ForegroundMapLocation()
    @State private var selectedID: UUID?
    @State private var adding = false
    @State private var addingRestaurant = false
    @State private var initialized = false
    @State private var headerHeight: CGFloat = 150

    private enum HomeMode { case map, list }
    private var mapped: [MapPlace] { pinGroups.flatMap(\.places) }
    private var unmappedCount: Int { places.count - mapped.count }
    private var selectedPlace: Binding<MapPlace?> {
        Binding(get: { places.first { $0.id == selectedID } }, set: { selectedID = $0?.id })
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
                                map(topInset: 0)
                            }
                        } else {
                            map(topInset: headerHeight).overlay(alignment: .top) { measuredHeader }
                        }
                    }.onPreferenceChange(MapHeaderHeight.self) { headerHeight = $0 }
                } else {
                    VStack(spacing: 0) {
                        floatingHeader.padding(16)
                        placeList
                    }
                }
            }
            .background(FoodLogStyle.page)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $addingRestaurant) { RestaurantEditor() }
            .sheet(isPresented: $adding) { VisitEditor() }
            .sheet(item: selectedPlace) { place in
                RestaurantMapSheet(restaurant: place.restaurant)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
            .onAppear {
                guard !initialized else { return }
                initialized = true
                camera = savedPlacesCamera
                location.locate(requestPermission: false)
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
                Button { addingRestaurant = true } label: {
                    Image(systemName: "magnifyingglass").frame(width: 44, height: 44)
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
        floatingHeader.padding(16).background {
            GeometryReader { proxy in Color.clear.preference(key: MapHeaderHeight.self, value: proxy.size.height) }
        }
    }

    private var floatingHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            headerLayout {
                HStack(spacing: 8) {
                    Image(systemName: "fork.knife.circle.fill")
                        .font(.title2).foregroundStyle(FoodLogStyle.forest).accessibilityHidden(true)
                    Text("FoodLog").font(.headline).foregroundStyle(FoodLogStyle.ink)
                }
                if !textSize.isAccessibilitySize { Spacer(minLength: 8) }
                Picker("보기 방식", selection: $mode) {
                    Text("지도").tag(HomeMode.map)
                    Text("리스트").tag(HomeMode.list)
                }.pickerStyle(.segmented).frame(maxWidth: 180)
                    .accessibilityIdentifier("지도 리스트 전환")
                Button { addingRestaurant = true } label: {
                    Image(systemName: "magnifyingglass").frame(width: 44, height: 44)
                }.accessibilityLabel("가게 검색·등록")
            }
            .padding(10)
            .background(FoodLogStyle.page, in: RoundedRectangle(cornerRadius: 28))
            .overlay { RoundedRectangle(cornerRadius: 28).strokeBorder(FoodLogStyle.sage, lineWidth: 1) }
            .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
            headerLayout {
                Text("내 가게 \(places.count)곳 · 방문 \(places.filter { $0.visitCount > 0 }.count)곳")
                    .font(.caption.weight(.medium)).foregroundStyle(FoodLogStyle.ink)
                if !textSize.isAccessibilitySize { Spacer() }
                if pendingCount > 0 {
                    Button(action: onOpenCandidates) {
                        JournalBadge(title: "확인 대기 \(pendingCount)", systemImage: "tray.full", pending: true)
                    }.accessibilityIdentifier("대기 후보 보기")
                }
            }.padding(.horizontal, 12).padding(.vertical, 6)
                .background(FoodLogStyle.page.opacity(0.96), in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private func map(topInset: CGFloat) -> some View {
        NaverDiaryMap(camera: $camera, groups: pinGroups, topContentInset: topInset,
                      userCoordinate: location.authorized ? location.coordinate : nil,
                      onSelect: { selectedID = $0 }, onUserMove: { location.cancel() })
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                if places.isEmpty {
                    Text("아직 기록한 맛집이 없어요")
                        .font(.headline).foregroundStyle(FoodLogStyle.ink)
                    Text("가게를 등록하고 위치를 정하면 지도에서 볼 수 있어요. 다녀온 뒤 방문 기록을 남겨 보세요.")
                        .font(.caption).foregroundStyle(.secondary)
                } else if unmappedCount > 0 {
                    Button { mode = .list } label: {
                        Label("위치 없는 \(unmappedCount)곳 · 리스트에서 보기", systemImage: "mappin.slash")
                            .font(.caption.weight(.medium))
                    }.accessibilityIdentifier("위치 없는 가게 보기")
                }
                if let message = location.message { Text(message).font(.caption).foregroundStyle(.secondary).accessibilityIdentifier("지도 위치 안내") }
                HStack(spacing: 12) {
                    Button { location.locate(requestPermission: true) } label: {
                        Image(systemName: location.isLoading ? "hourglass" : "location.fill").frame(width: 44, height: 44)
                    }.background(FoodLogStyle.page, in: Circle()).disabled(location.isLoading).accessibilityLabel("현재 위치").accessibilityIdentifier("현재 위치")
                    Button { location.cancel(); camera = savedPlacesCamera } label: {
                        Image(systemName: "viewfinder").frame(width: 44, height: 44)
                    }.background(FoodLogStyle.page, in: Circle()).disabled(mapped.isEmpty).accessibilityLabel("전체 가게")
                    Spacer(minLength: 0)
                    newVisitButton
                }.font(.subheadline.weight(.medium))
            }
            .padding(16).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
            .padding(.horizontal, 16).padding(.vertical, 12)
        }
    }

    private var newVisitButton: some View {
        Button { adding = true } label: {
            Label("방문 기록", systemImage: "plus").font(.subheadline.weight(.semibold))
                .padding(.horizontal, 16).frame(minHeight: 44)
                .foregroundStyle(.white).background(FoodLogStyle.action, in: Capsule())
        }.accessibilityLabel("방문 기록 추가")
    }

    private var placeList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                JournalSectionHeading(title: "다녀온 곳과 저장한 가게", detail: "최근 방문순")
                if places.isEmpty {
                    JournalEmptyView(title: "기억하고 싶은 가게부터", message: "검색으로 가게를 확인하고 나만의 기록을 남겨 보세요.", systemImage: "map")
                }
                ForEach(places) { place in
                    Button { selectedID = place.id } label: {
                        VStack(alignment: .leading, spacing: 12) {
                            headerLayout {
                                Text(place.restaurant.name).font(.title3.weight(.semibold)).foregroundStyle(FoodLogStyle.ink)
                                if !textSize.isAccessibilitySize { Spacer() }
                                Text(place.visitCount == 0 ? "저장한 가게" : "\(place.visitCount)회 방문").font(.caption.weight(.medium)).foregroundStyle(FoodLogStyle.forest)
                            }
                            if !place.restaurant.address.isEmpty { Text(place.restaurant.address).font(.caption).foregroundStyle(.secondary) }
                            if let latest = place.latestVisit {
                                Text(latest.formatted(.dateTime.year().month(.abbreviated).day().hour().minute())).font(.caption).foregroundStyle(.secondary)
                                if !latest.memo.isEmpty { Text(latest.memo).font(.subheadline).foregroundStyle(FoodLogStyle.ink).lineLimit(3) }
                            } else { Text("아직 방문 기록이 없어요").font(.caption).foregroundStyle(.secondary) }
                            if place.coordinate == nil { JournalBadge(title: "지도 위치 없음", systemImage: "mappin.slash", pending: true) }
                            if place.includesSimulation { JournalBadge(title: "모의 기록 포함", systemImage: "testtube.2", pending: true) }
                        }.journalCard()
                    }.buttonStyle(.plain).accessibilityIdentifier("방문한 가게 \(place.restaurant.name)")
                }
            }.frame(maxWidth: 720).padding(20).frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            HStack { Spacer(); newVisitButton }.padding(.horizontal, 20).padding(.vertical, 8)
                .background(FoodLogStyle.page.opacity(0.96))
        }
        .accessibilityIdentifier("방문한 가게 리스트")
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

private struct MapHeaderHeight: PreferenceKey {
    static var defaultValue: CGFloat { 0 }
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}
