import SwiftUI
import SwiftData

struct DiaryRootView: View {
    @Environment(GeofenceService.self) private var detection
    @Environment(\.scenePhase) private var phase
    @Query(filter: #Predicate<VisitCandidate> { $0.status == "pending" }) private var pending: [VisitCandidate]
    @Query(filter: #Predicate<DwellEvent> { $0.status == "pending" }) private var pendingDwells: [DwellEvent]
    @State private var selectedTab = 0
    var body: some View {
        @Bindable var detection = detection
        TabView(selection: $selectedTab) {
            VisitedPlacesHomeView(pendingCount: pending.count, onOpenCandidates: { selectedTab = 2 })
                .tabItem { Label("기록", systemImage: "book.closed") }.tag(0)
            RestaurantListView().tabItem { Label("가게", systemImage: "fork.knife") }.tag(1)
            CandidateListView().tabItem { Label("확인 대기", systemImage: "tray") }.badge(pending.count + pendingDwells.count).tag(2)
            DetectionView().tabItem { Label("자동 감지", systemImage: "location.circle") }.tag(3)
        }
        // Dark olive dock where the system honors bar backgrounds (pre-glass tab bars); the iOS 26+ glass bar keeps its material.
        .toolbarBackground(FoodLogStyle.dock, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
        .toolbarColorScheme(.dark, for: .tabBar)
        .onChange(of: phase) { _, value in if value == .active { detection.refresh() } }
        .sheet(item: $detection.route) { route in CandidateDestination(candidateID: route.id) }
        .sheet(item: $detection.dwellRoute) { route in DwellReviewView(eventID: route.id) }
        .alert("확인이 필요해요", isPresented: Binding(get: { detection.errorMessage != nil }, set: { if !$0 { detection.errorMessage = nil } })) {
            Button("확인") { detection.errorMessage = nil }
        } message: { Text(detection.errorMessage ?? "") }
    }
}

struct VisitRow: View {
    let visit: Visit
    let name: String
    var photoSummary: VisitPhotoSummary? = nil
    @Environment(\.dynamicTypeSize) private var textSize
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            if !textSize.isAccessibilitySize {
                VStack(spacing: 4) {
                    Text(visit.formatted(.dateTime.month(.abbreviated))).font(.caption.weight(.medium))
                    Text(visit.formatted(.dateTime.day())).font(.system(.title2, design: .rounded, weight: .bold))
                }
                .foregroundStyle(FoodLogStyle.forest).frame(minWidth: 44).padding(10)
                .background(FoodLogStyle.sage, in: RoundedRectangle(cornerRadius: 14))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(visit.formatted(.dateTime.year().month(.wide).day()))
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(name).font(.headline).foregroundStyle(FoodLogStyle.ink)
                if !visit.memo.isEmpty { Text(visit.memo).font(.subheadline).foregroundStyle(.secondary).lineLimit(3) }
                VisitDetailChips(companions: visit.companions, menu: visit.menu)
                HStack(spacing: 8) {
                    Text(visit.formatted(.dateTime.year().month(.abbreviated).day().hour().minute())).font(.caption).foregroundStyle(.secondary)
                    if let photoSummary, textSize.isAccessibilitySize {
                        Label("사진 \(photoSummary.count)장", systemImage: "photo").font(.caption).foregroundStyle(FoodLogStyle.forest)
                    }
                }
                if visit.source == "simulation" { JournalBadge(title: "모의 기록", systemImage: "testtube.2", pending: true) }
            }.frame(maxWidth: .infinity, alignment: .leading)
            if let photoSummary, !textSize.isAccessibilitySize {
                VisitPhotoThumbnail(summary: photoSummary, size: 54, cornerRadius: 12)
            }
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary).padding(.top, 5)
        }.padding(.vertical, 2)
    }
}

struct RestaurantListView: View {
    @Query(sort: \Restaurant.name) private var places: [Restaurant]
    @Query private var visits: [Visit]
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var adding = false
    @State private var query = ""
    @State private var sortOrder = SortOrder.name
    @State private var thumbnails: [UUID: VisitPhotoSummary] = [:]
    @Environment(DiaryStore.self) private var store

    private enum SortOrder: String, CaseIterable {
        case name = "이름순"
        case mostVisited = "방문 많은 순"
        case newest = "최근 등록순"
    }

    private var visitCounts: [UUID: Int] {
        var counts: [UUID: Int] = [:]
        for visit in visits { counts[visit.restaurantID, default: 0] += 1 }
        return counts
    }

    private var filteredPlaces: [Restaurant] {
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matching = keyword.isEmpty ? places : places.filter {
            $0.name.localizedCaseInsensitiveContains(keyword)
                || $0.address.localizedCaseInsensitiveContains(keyword)
        }
        switch sortOrder {
        case .name:
            return matching
        case .mostVisited:
            let counts = visitCounts
            return matching.sorted { lhs, rhs in
                let left = counts[lhs.id, default: 0]
                let right = counts[rhs.id, default: 0]
                if left != right { return left > right }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
        case .newest:
            return matching.sorted { lhs, rhs in
                if lhs.createdAt != rhs.createdAt { return lhs.createdAt > rhs.createdAt }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
        }
    }

    private var rowHeaderLayout: AnyLayout {
        textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
    }

    var body: some View {
        let counts = visitCounts
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    if !places.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            JournalSearchField(placeholder: "가게 이름·주소 검색", text: $query, identifier: "가게 목록 검색")
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(SortOrder.allCases, id: \.self) { order in
                                        JournalChip(title: order.rawValue, selected: sortOrder == order) {
                                            sortOrder = order
                                        }
                                    }
                                }
                            }
                        }
                    }
                    JournalSectionHeading(title: "저장한 가게", detail: "\(filteredPlaces.count)곳")
                    if places.isEmpty {
                        JournalEmptyView(title: "기억하고 싶은 가게부터", message: "이름만으로 등록할 수 있어요. 자동 감지를 켤 때 가게 위치를 추가해 주세요.", systemImage: "fork.knife")
                    } else if filteredPlaces.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            JournalEmptyView(title: "검색한 가게를 찾지 못했어요", message: "다른 이름이나 주소로 찾아보거나 새 가게를 등록해 보세요.", systemImage: "magnifyingglass")
                            Button("검색 초기화") { query = "" }
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(FoodLogStyle.forest)
                                .frame(minHeight: 44)
                        }
                    } else {
                        ForEach(filteredPlaces) { place in
                            let count = counts[place.id, default: 0]
                            let missingLocation = place.latitude == nil || place.longitude == nil
                            NavigationLink { RestaurantDetailView(place: place) } label: {
                                HStack(alignment: .top, spacing: 14) {
                                    if !textSize.isAccessibilitySize {
                                        PlaceThumbnail(summary: thumbnails[place.id], visited: count > 0)
                                    }
                                    VStack(alignment: .leading, spacing: 8) {
                                        rowHeaderLayout {
                                            Text(place.name).font(.title3.weight(.semibold)).foregroundStyle(FoodLogStyle.ink)
                                            if !textSize.isAccessibilitySize { Spacer() }
                                            Text(count == 0 ? "방문 전" : "\(count)회 방문")
                                                .font(.caption.weight(.medium))
                                                .foregroundStyle(count == 0 ? Color.secondary : FoodLogStyle.accent)
                                        }
                                        Text(place.address.isEmpty ? "주소 미등록" : place.address).font(.subheadline).foregroundStyle(.secondary)
                                        if place.monitoringEnabled || missingLocation {
                                            rowHeaderLayout {
                                                if place.monitoringEnabled { JournalBadge(title: "감지 희망 가게", systemImage: "location") }
                                                if missingLocation { JournalBadge(title: "지도 위치 없음", systemImage: "mappin.slash", pending: true) }
                                            }
                                        }
                                    }.frame(maxWidth: .infinity, alignment: .leading)
                                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary).padding(.top, 4)
                                }.journalCard()
                            }.buttonStyle(.plain).accessibilityIdentifier(place.name)
                        }
                    }
                }.frame(maxWidth: 720).padding(20).frame(maxWidth: .infinity)
            }
            .background(FoodLogStyle.page)
            .navigationTitle("나의 가게").navigationBarTitleDisplayMode(.inline)
            .task(id: visits.map { "\($0.id):\($0.updatedAt.timeIntervalSince1970)" }) {
                var loaded: [UUID: VisitPhotoSummary] = [:]
                let byRestaurant = Dictionary(grouping: visits, by: \.restaurantID)
                for (id, items) in byRestaurant {
                    guard let pick = RepresentativePhoto.pick(visits: items, photos: { (try? store.photos(for: $0)) ?? [] }),
                          let image = await VisitPhotoDecoder.image(id: pick.photo.id, data: pick.photo.data, maxPixel: 200) else { continue }
                    if Task.isCancelled { return }
                    loaded[id] = VisitPhotoSummary(image: image, count: pick.count)
                }
                thumbnails = loaded
            }
            .toolbar { Button("가게 추가", systemImage: "plus") { adding = true } }
            .sheet(isPresented: $adding) { RestaurantEditor() }
        }
    }
}

struct RestaurantDetailView: View {
    let place: Restaurant
    @Environment(DiaryStore.self) private var store
    @Environment(GeofenceService.self) private var detection
    @Environment(\.dismiss) private var dismiss
    @Query private var visits: [Visit]
    @State private var photoSummaries: [UUID: VisitPhotoSummary] = [:]
    @State private var totalPhotoCount = 0
    @State private var otherMonitoredPlaceName: String?
    @State private var searching = false
    @State private var editing = false
    @State private var adding = false
    @State private var deleting = false
    init(place: Restaurant) {
        self.place = place
        let id = place.id
        _visits = Query(filter: #Predicate<Visit> { $0.restaurantID == id }, sort: \Visit.visitedAt, order: .reverse)
    }
    private var hasCoordinates: Bool {
        place.latitude != nil && place.longitude != nil
    }
    private var deleteDialogTitle: String {
        if totalPhotoCount > 0 {
            return "가게와 연결된 방문 \(visits.count)개, 사진 \(totalPhotoCount)장, 방문 후보를 삭제할까요?"
        }
        return "가게와 연결된 방문 \(visits.count)개, 방문 후보를 삭제할까요?"
    }
    private var refreshKey: String {
        let visitsKey = visits.map { "\($0.id):\($0.updatedAt.timeIntervalSince1970)" }.joined(separator: ",")
        return "\(visitsKey)|\(place.monitoringEnabled)|\(detection.monitoringStatus)"
    }
    var body: some View {
        BrandPage {
            VStack(alignment: .leading, spacing: 12) {
                if let hero = visits.lazy.compactMap({ photoSummaries[$0.id] }).first {
                    Color.clear.frame(height: 170)
                        .overlay { Image(uiImage: hero.image).resizable().scaledToFill().saturation(1.1).accessibilityHidden(true) }
                        .clipShape(RoundedRectangle(cornerRadius: 20))
                        .shadow(color: .black.opacity(0.08), radius: 10, y: 3)
                }
                Text(place.name).font(.title3.weight(.bold)).foregroundStyle(FoodLogStyle.ink)
                if !place.address.isEmpty {
                    Label(place.address, systemImage: "mappin").font(.subheadline).foregroundStyle(.secondary)
                }
                if visits.contains(where: { $0.source == "simulation" }) {
                    JournalBadge(title: "모의 기록 포함", systemImage: "testtube.2", pending: true)
                }
                HStack(spacing: 10) {
                    StatTile(value: "\(visits.count)회", label: "확정 방문")
                    if let latest = visits.first {
                        StatTile(value: latest.formatted(.dateTime.month(.abbreviated).day()), label: "지난 방문")
                    }
                }
                if let latest = visits.first, !(latest.memo.isEmpty && latest.companions.isEmpty && latest.menu.isEmpty) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("최근 나의 기록").font(.caption.weight(.semibold)).foregroundStyle(FoodLogStyle.accent)
                        VisitDetailChips(companions: latest.companions, menu: latest.menu)
                        if !latest.memo.isEmpty { Text(latest.memo).font(.subheadline).foregroundStyle(FoodLogStyle.ink).lineLimit(3) }
                    }.editorialCard(padding: 16)
                }
                Button { adding = true } label: { Label("방문 기록 추가", systemImage: "plus") }
                    .buttonStyle(BrandButtonStyle(kind: .accent))
            }
            BrandCard(title: "이곳에서의 기억") {
                if visits.isEmpty { Text("아직 확정한 방문이 없어요.").font(.subheadline).foregroundStyle(.secondary) }
                ForEach(Array(visits.enumerated()), id: \.element.id) { index, visit in
                    if index > 0 { Divider().overlay(FoodLogStyle.border) }
                    NavigationLink { VisitDetailView(visit: visit) } label: {
                        VisitRow(visit: visit, name: place.name, photoSummary: photoSummaries[visit.id])
                    }.buttonStyle(.plain)
                }
            }
            BrandCard(title: "외부 가게 정보") {
                Button { searching = true } label: { Label("네이버 가게 정보 조회", systemImage: "magnifyingglass") }
                    .buttonStyle(BrandButtonStyle(kind: .secondary))
                Link(destination: naverSearchURL(place.name + " " + place.address)) {
                    Label("네이버에서 리뷰·정보 찾아보기", systemImage: "arrow.up.right.square").font(.subheadline.weight(.medium))
                        .foregroundStyle(FoodLogStyle.forest).frame(maxWidth: .infinity)
                }
            }
            BrandCard(title: "방문을 기억하는 방법", footer: "현재 한 곳만 선택할 수 있어요. 다른 가게를 켜면 이전 가게 감지를 끕니다. 좌표와 위치 권한이 필요해요.") {
                Toggle("이 가게 자동 감지", isOn: Binding(get: { place.monitoringEnabled }, set: { detection.chooseRestaurant($0 ? place.id : nil) }))
                    .tint(FoodLogStyle.action).font(.subheadline.weight(.medium)).foregroundStyle(FoodLogStyle.ink)
                    .disabled(!hasCoordinates)
                if !hasCoordinates {
                    Text("좌표를 추가하면 자동 감지를 켤 수 있어요.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("가게 위치 추가하기", systemImage: "mappin.and.ellipse") { editing = true }
                        .font(.subheadline.weight(.medium)).tint(FoodLogStyle.forest)
                } else if place.monitoringEnabled {
                    Text(detection.monitoringStatus).font(.caption).foregroundStyle(FoodLogStyle.forest)
                } else if let otherName = otherMonitoredPlaceName {
                    Text("이 가게는 자동 감지가 꺼져 있어요. 켜면 ‘\(otherName)’ 대신 이 가게를 감지해요.")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("이 가게는 자동 감지가 꺼져 있어요.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Button("가게 삭제", role: .destructive) { deleting = true }.buttonStyle(BrandButtonStyle(kind: .destructive))
        }
        .navigationTitle("가게 정보").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("가게 수정") { editing = true } }
        .task(id: refreshKey) {
            var summaries: [UUID: VisitPhotoSummary] = [:]
            var total = 0
            for visit in visits {
                guard let items = try? store.photos(for: visit.id) else { continue }
                total += items.count
                if let first = items.first,
                   let image = await VisitPhotoDecoder.image(id: first.id, data: first.data, maxPixel: 240) {
                    summaries[visit.id] = VisitPhotoSummary(image: image, count: items.count)
                }
                if Task.isCancelled { return }
            }
            photoSummaries = summaries
            totalPhotoCount = total
            otherMonitoredPlaceName = (try? store.restaurants().first(where: { $0.monitoringEnabled && $0.id != place.id })?.name)
        }
        .sheet(isPresented: $searching) { PlaceSearchView(query: place.name) }
        .sheet(isPresented: $editing) { RestaurantEditor(place: place) }
        .sheet(isPresented: $adding) { VisitEditor(restaurantID: place.id) }
        .confirmationDialog(deleteDialogTitle, isPresented: $deleting, titleVisibility: .visible) {
            Button("가게와 기록 삭제", role: .destructive) {
                do { try store.deleteRestaurant(place.id); detection.refresh(); dismiss() }
                catch { detection.errorMessage = "삭제하지 못했어요. 기존 기록을 유지했어요." }
            }
        }
    }
}

struct VisitDetailView: View {
    let visit: Visit
    @Query private var places: [Restaurant]
    @Query private var photos: [VisitPhoto]
    @Environment(DiaryStore.self) private var store
    @Environment(GeofenceService.self) private var detection
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var deleting = false
    init(visit: Visit) {
        self.visit = visit
        let id = visit.id
        _photos = Query(filter: #Predicate { $0.visitID == id }, sort: \VisitPhoto.position)
    }
    var body: some View {
        BrandPage {
            VStack(alignment: .leading, spacing: 12) {
                JournalBadge(title: "나의 식사 기록", systemImage: "book.closed")
                Text(places.first(where: { $0.id == visit.restaurantID })?.name ?? "삭제된 가게")
                    .font(.title3.weight(.bold)).foregroundStyle(FoodLogStyle.ink)
                Label(visit.formatted(.dateTime.year().month(.wide).day().hour().minute()), systemImage: "calendar").font(.subheadline).foregroundStyle(.secondary)
                if visit.source == "simulation" { JournalBadge(title: "모의 감지로 만든 테스트 기록", systemImage: "testtube.2", pending: true) }
                else if visit.source == "geofence" { Text("방문 후보를 직접 확인한 기록").font(.caption).foregroundStyle(.secondary) }
            }
            if !photos.isEmpty {
                BrandCard(title: "음식 사진") {
                    VisitPhotoStrip(photos: photos.map { VisitPhotoDraft(id: $0.id, data: $0.data) })
                }
            }
            if !visit.companions.isEmpty || !visit.menu.isEmpty {
                BrandCard(title: "이날의 식탁") {
                    if !visit.companions.isEmpty { BrandRow(label: "누구랑", systemImage: "person.2", value: visit.companions) }
                    if !visit.companions.isEmpty && !visit.menu.isEmpty { Divider().overlay(FoodLogStyle.border) }
                    if !visit.menu.isEmpty { BrandRow(label: "먹은 메뉴", systemImage: "fork.knife", value: visit.menu) }
                }
            }
            if !visit.memo.isEmpty {
                BrandCard(title: "이날의 메모") {
                    Text(visit.memo).font(.body).lineSpacing(6).foregroundStyle(FoodLogStyle.ink).textSelection(.enabled)
                }
            }
            Button("방문 기록 삭제", role: .destructive) { deleting = true }.buttonStyle(BrandButtonStyle(kind: .destructive))
        }
        .navigationTitle("방문 기록").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("기록 수정") { editing = true } }
        .sheet(isPresented: $editing) { VisitEditor(visit: visit) }
        .confirmationDialog(photos.isEmpty ? "이 방문 기록을 삭제할까요?" : "이 방문 기록과 첨부 사진 \(photos.count)장을 삭제할까요?", isPresented: $deleting, titleVisibility: .visible) {
            Button("방문 기록 삭제", role: .destructive) {
                do { try store.deleteVisit(visit.id); dismiss() }
                catch { detection.errorMessage = "기록을 삭제하지 못했어요." }
            }
        }
    }
}

struct CandidateListView: View {
    @Query(filter: #Predicate<VisitCandidate> { $0.status == "pending" }, sort: \VisitCandidate.detectedAt, order: .reverse) private var candidates: [VisitCandidate]
    @Query private var places: [Restaurant]
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    Text("근처에서 감지된 가게예요. 직접 확인한 방문만 기록돼요.").font(.subheadline).foregroundStyle(.secondary)
                    DwellPendingSection()
                    JournalSectionHeading(title: "방문 후보", detail: "\(candidates.count)개 확인 대기")
                    if candidates.isEmpty {
                        JournalEmptyView(title: "확인할 방문이 없어요", message: "새로운 후보가 생기면 이곳에 준비해 둘게요. 기다리는 동안 직접 식사 기록을 남길 수 있어요.", systemImage: "tray")
                    } else {
                        ForEach(candidates) { candidate in
                            NavigationLink { CandidateDetailView(candidate: candidate) } label: {
                                VStack(alignment: .leading, spacing: 14) {
                                    JournalBadge(title: candidate.isSimulated ? "모의 감지 · 테스트 후보" : "방문 확인 필요", systemImage: candidate.isSimulated ? "testtube.2" : "location", pending: true)
                                    HStack {
                                        Text(places.first(where: { $0.id == candidate.proposedRestaurantID })?.name ?? "삭제된 가게").font(.title3.weight(.semibold)).foregroundStyle(FoodLogStyle.ink)
                                        Spacer()
                                        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                                    }
                                    Text(candidate.detectedAt.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                                    Text("실제로 다녀온 곳인지 알려주세요.").font(.subheadline).foregroundStyle(FoodLogStyle.ochre)
                                }.journalCard()
                            }.buttonStyle(.plain)
                        }
                    }
                }.frame(maxWidth: 720).padding(20).frame(maxWidth: .infinity)
            }
            .background(FoodLogStyle.page)
            .navigationTitle("확인 대기").navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct CandidateDetailView: View {
    let candidate: VisitCandidate
    @Environment(DiaryStore.self) private var store
    @Environment(GeofenceService.self) private var detection
    @Environment(\.dismiss) private var dismiss
    @Query private var places: [Restaurant]
    @State private var confirmMode: ConfirmMode?

    private enum ConfirmMode: Identifiable {
        case samePlace
        case otherPlace
        var id: Int { self == .samePlace ? 0 : 1 }
    }

    var body: some View {
        BrandPage {
            VStack(alignment: .leading, spacing: 12) {
                JournalBadge(title: candidate.isSimulated ? "모의 방문 후보" : "아직 확정하지 않은 방문", systemImage: "location", pending: true)
                Text(places.first(where: { $0.id == candidate.proposedRestaurantID })?.name ?? "삭제된 가게")
                    .font(.title3.weight(.bold)).foregroundStyle(FoodLogStyle.ink)
                Text(candidate.isSimulated ? "모의 이벤트로 만든 테스트 후보예요." : "이 가게 근처에서 진입 이벤트가 있었어요. 실제 방문 여부는 직접 확인해 주세요.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            BrandCard(footer: "감지 시각은 실제 입장 시각과 다를 수 있어요.") {
                BrandRow(label: "감지 시각", systemImage: "clock", value: candidate.detectedAt.formatted(date: .abbreviated, time: .shortened))
            }
            BrandCard(title: "다녀온 곳인가요?") {
                Button { confirmMode = .samePlace } label: {
                    Label("방문했어요 · 기록 확인", systemImage: "checkmark.circle.fill")
                }.buttonStyle(BrandButtonStyle(kind: .accent)).disabled(candidate.status != "pending")
                Button { confirmMode = .otherPlace } label: {
                    Label("다른 가게예요", systemImage: "arrow.triangle.2.circlepath")
                }.buttonStyle(BrandButtonStyle(kind: .secondary)).disabled(candidate.status != "pending")
                Button("나중에 확인") { dismiss() }
                    .font(.subheadline.weight(.medium)).tint(FoodLogStyle.forest).frame(maxWidth: .infinity)
            }
            Button("지나갔어요", role: .destructive) {
                do { try store.dismiss(candidateID: candidate.id); detection.cancelNotification(candidateID: candidate.id); dismiss() }
                catch { detection.errorMessage = "후보를 처리하지 못했어요." }
            }.buttonStyle(BrandButtonStyle(kind: .destructive)).disabled(candidate.status != "pending")
            if candidate.status != "pending" { Text("이미 처리한 후보예요.").font(.subheadline).foregroundStyle(.secondary) }
        }
        .navigationTitle("방문 확인").navigationBarTitleDisplayMode(.inline)
        .sheet(item: $confirmMode) { mode in
            VisitEditor(candidate: candidate, pickRestaurantImmediately: mode == .otherPlace, onSaved: { dismiss() })
        }
    }
}
struct CandidateDestination: View {
    let candidateID: UUID
    @Query private var candidates: [VisitCandidate]
    @Query private var visits: [Visit]
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Group {
                if let candidate = candidates.first(where: { $0.id == candidateID }) {
                    if candidate.status == "pending" { CandidateDetailView(candidate: candidate) }
                    else if let id = candidate.confirmedVisitID, let visit = visits.first(where: { $0.id == id }) { VisitDetailView(visit: visit) }
                    else { BrandPage { JournalEmptyView(title: "이미 처리한 후보예요", message: "기록이 삭제되었거나 후보 보관 기간이 지났어요.", systemImage: "checkmark.circle") } }
                } else { BrandPage { JournalEmptyView(title: "후보를 찾을 수 없어요", message: "삭제되었거나 보관 기간이 지난 후보예요.", systemImage: "tray") } }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } } }
        }
    }
}

/// Big number over a small label, used for a restaurant's visit summary.
struct StatTile: View {
    let value: String
    let label: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title3.weight(.bold)).foregroundStyle(FoodLogStyle.forest)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .editorialCard(padding: 14)
        .accessibilityElement(children: .combine)
    }
}

/// 56×56 rounded food photo for a place, or the fork/bookmark icon when it has no photo.
struct PlaceThumbnail: View {
    let summary: VisitPhotoSummary?
    let visited: Bool
    var body: some View {
        Group {
            if let summary {
                Image(uiImage: summary.image).resizable().scaledToFill()
            } else {
                Image(systemName: visited ? "fork.knife" : "bookmark")
                    .font(.title3.weight(.medium)).foregroundStyle(FoodLogStyle.forest)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(FoodLogStyle.sage)
            }
        }
        .frame(width: 56, height: 56)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .accessibilityHidden(true)
    }
}
