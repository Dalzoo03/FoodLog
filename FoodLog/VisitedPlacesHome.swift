import SwiftUI
import SwiftData
import MapKit

struct VisitedPlacesHomeView: View {
    let pendingCount: Int
    let onOpenCandidates: () -> Void
    @Query private var restaurants: [Restaurant]
    @Query private var visits: [Visit]
    @Environment(\.scenePhase) private var scenePhase
    @State private var mode = HomeMode.map
    @State private var camera: MapCameraPosition = .automatic
    @State private var location = ForegroundMapLocation()
    @State private var selectedID: UUID?
    @State private var adding = false
    @State private var initialized = false

    private enum HomeMode { case map, list }
    private var places: [VisitedPlaceSummary] { VisitedPlaceSummary.make(restaurants: restaurants, visits: visits) }
    private var mapped: [VisitedPlaceSummary] { places.filter { $0.coordinate != nil } }
    private var unmappedCount: Int { places.count - mapped.count }
    private var selectedPlace: Binding<VisitedPlaceSummary?> {
        Binding(get: { places.first { $0.id == selectedID } }, set: { selectedID = $0?.id })
    }
    private var koreaOverview: MapCameraPosition {
        .region(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 36.5, longitude: 127.8), span: MKCoordinateSpan(latitudeDelta: 6, longitudeDelta: 6)))
    }

    private var savedPlacesCamera: MapCameraPosition {
        guard let region = VisitedPlaceSummary.mapRegion(for: mapped) else { return koreaOverview }
        return .region(region)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("방문한 가게 \(places.count)곳").font(.subheadline.weight(.medium)).foregroundStyle(FoodLogStyle.ink)
                        Spacer()
                        if pendingCount > 0 {
                            Button(action: onOpenCandidates) {
                                Label("확인 대기 \(pendingCount)", systemImage: "tray.full").font(.caption.weight(.semibold))
                            }.foregroundStyle(FoodLogStyle.ochre).accessibilityIdentifier("대기 후보 보기")
                        }
                    }
                    Picker("보기 방식", selection: $mode) {
                        Label("지도", systemImage: "map").tag(HomeMode.map)
                        Label("리스트", systemImage: "list.bullet").tag(HomeMode.list)
                    }.pickerStyle(.segmented).accessibilityIdentifier("지도 리스트 전환")
                }.padding(.horizontal, 20).padding(.vertical, 12).background(FoodLogStyle.page)
                if mode == .map { map }
                else { placeList }
            }
            .background(FoodLogStyle.page)
            .navigationTitle("나의 맛집 지도").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("방문 기록 추가", systemImage: "plus") { adding = true } }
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
            .onChange(of: restaurants.map(\.updatedAt)) { _, _ in
                if !camera.positionedByUser { camera = savedPlacesCamera }
            }
            .onChange(of: location.fixSequence) { _, _ in centerOnUser() }
            .onChange(of: scenePhase) { _, value in if value == .active { location.refreshAuthorization() } }
        }
    }

    private var map: some View {
        Map(position: $camera) {
            if location.authorized, let coordinate = location.coordinate {
                Annotation("마지막으로 확인한 내 위치", coordinate: coordinate) {
                    Circle().fill(.blue.opacity(0.15)).frame(width: 30, height: 30)
                        .overlay(Circle().fill(.blue).frame(width: 14, height: 14).overlay(Circle().stroke(.white, lineWidth: 2)))
                        .accessibilityLabel("마지막으로 확인한 내 위치")
                        .allowsHitTesting(false)
                }
            }
            ForEach(mapped) { place in
                if let coordinate = place.coordinate {
                    Annotation(place.restaurant.name, coordinate: coordinate, anchor: .bottom) {
                        Button { selectedID = place.id } label: {
                            VStack(spacing: 0) {
                                if place.includesSimulation {
                                    Text("모의").font(.caption2.weight(.semibold))
                                        .foregroundStyle(FoodLogStyle.ochre).padding(.horizontal, 6).padding(.vertical, 3)
                                        .background(FoodLogStyle.pending, in: Capsule())
                                }
                                Image(systemName: "fork.knife")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(.white).frame(width: 44, height: 44)
                                    .background(FoodLogStyle.action, in: Circle())
                                    .overlay(Circle().stroke(.white, lineWidth: 2))
                                Image(systemName: "triangle.fill").font(.system(size: 10))
                                    .rotationEffect(.degrees(180)).foregroundStyle(FoodLogStyle.action).offset(y: -2)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(place.restaurant.name), \(place.restaurant.address), 방문 \(place.visitCount)회\(place.includesSimulation ? ", 모의 기록 포함" : "")")
                        .accessibilityIdentifier("지도 핀 \(place.restaurant.name)")
                    }
                }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .mapControls { MapCompass(); MapScaleView() }
        .accessibilityIdentifier("방문 지도")
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                if places.isEmpty {
                    Text("다녀온 곳을 나만의 지도로")
                        .font(.headline).foregroundStyle(FoodLogStyle.ink)
                    Text("첫 방문을 기록하면 가게가 지도에 표시돼요. 현재 위치를 사용하면 내 주변으로 이동해요.")
                        .font(.caption).foregroundStyle(.secondary)
                } else if unmappedCount > 0 {
                    Button { mode = .list } label: {
                        Label("위치 없는 \(unmappedCount)곳 · 리스트에서 보기", systemImage: "mappin.slash")
                            .font(.caption.weight(.medium))
                    }.accessibilityIdentifier("위치 없는 가게 보기")
                }
                if let message = location.message { Text(message).font(.caption).foregroundStyle(.secondary).accessibilityIdentifier("지도 위치 안내") }
                HStack {
                    Button { location.locate(requestPermission: true) } label: {
                        Label(location.isLoading ? "위치 확인 중" : "현재 위치", systemImage: "location.fill")
                    }.disabled(location.isLoading).accessibilityIdentifier("현재 위치")
                    Spacer()
                    Button { camera = savedPlacesCamera } label: {
                        Label("전체 가게", systemImage: "viewfinder")
                    }.disabled(mapped.isEmpty)
                }.font(.subheadline.weight(.medium))
            }
            .padding(16).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
            .padding(.horizontal, 16).padding(.vertical, 12)
        }
    }

    private var placeList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                JournalSectionHeading(title: "다녀온 곳", detail: "최근 방문순")
                if places.isEmpty {
                    JournalEmptyView(title: "첫 방문을 기록해 보세요", message: "직접 확인한 방문만 모아요. 저장만 한 가게는 가게 탭에서 확인할 수 있어요.", systemImage: "map")
                }
                ForEach(places) { place in
                    Button { selectedID = place.id } label: {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(alignment: .top) {
                                Text(place.restaurant.name).font(.title3.weight(.semibold)).foregroundStyle(FoodLogStyle.ink)
                                Spacer()
                                Text("\(place.visitCount)회 방문").font(.caption.weight(.medium)).foregroundStyle(FoodLogStyle.forest)
                            }
                            if !place.restaurant.address.isEmpty { Text(place.restaurant.address).font(.caption).foregroundStyle(.secondary) }
                            Text(place.latestVisit.visitedAt.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                            if !place.latestVisit.memo.isEmpty { Text(place.latestVisit.memo).font(.subheadline).foregroundStyle(FoodLogStyle.ink).lineLimit(3) }
                            if place.coordinate == nil { JournalBadge(title: "지도 위치 없음", systemImage: "mappin.slash", pending: true) }
                            if place.includesSimulation { JournalBadge(title: "모의 기록 포함", systemImage: "testtube.2", pending: true) }
                        }.journalCard()
                    }.buttonStyle(.plain).accessibilityIdentifier("방문한 가게 \(place.restaurant.name)")
                }
            }.frame(maxWidth: 720).padding(20).frame(maxWidth: .infinity)
        }.accessibilityIdentifier("방문한 가게 리스트")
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
