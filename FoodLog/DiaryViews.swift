import SwiftUI
import SwiftData

struct DiaryRootView: View {
    @Environment(GeofenceService.self) private var detection
    @Environment(\.scenePhase) private var phase
    @Query(filter: #Predicate<VisitCandidate> { $0.status == "pending" }) private var pending: [VisitCandidate]
    @State private var selectedTab = 0
    var body: some View {
        @Bindable var detection = detection
        TabView(selection: $selectedTab) {
            VisitedPlacesHomeView(pendingCount: pending.count, onOpenCandidates: { selectedTab = 2 })
                .tabItem { Label("기록", systemImage: "book.closed") }.tag(0)
            RestaurantListView().tabItem { Label("가게", systemImage: "fork.knife") }.tag(1)
            CandidateListView().tabItem { Label("확인 대기", systemImage: "tray") }.badge(pending.count).tag(2)
            DetectionView().tabItem { Label("자동 감지", systemImage: "location.circle") }.tag(3)
        }
        .onChange(of: phase) { _, value in if value == .active { detection.refresh() } }
        .sheet(item: $detection.route) { route in CandidateDestination(candidateID: route.id) }
        .alert("확인이 필요해요", isPresented: Binding(get: { detection.errorMessage != nil }, set: { if !$0 { detection.errorMessage = nil } })) {
            Button("확인") { detection.errorMessage = nil }
        } message: { Text(detection.errorMessage ?? "") }
    }
}

struct VisitRow: View {
    let visit: Visit
    let name: String
    @Environment(\.dynamicTypeSize) private var textSize
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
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
            VStack(alignment: .leading, spacing: 9) {
                Text(name).font(.headline).foregroundStyle(FoodLogStyle.ink)
                if !visit.memo.isEmpty { Text(visit.memo).font(.subheadline).foregroundStyle(.secondary).lineLimit(3) }
                Text(visit.formatted(.dateTime.year().month(.abbreviated).day().hour().minute())).font(.caption).foregroundStyle(.secondary)
                if visit.source == "simulation" { JournalBadge(title: "모의 기록", systemImage: "testtube.2", pending: true) }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary).padding(.top, 5)
        }.padding(.vertical, 2)
    }
}

struct RestaurantListView: View {
    @Query(sort: \Restaurant.name) private var places: [Restaurant]
    @State private var adding = false
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    Text("다시 찾고 싶은 곳들")
                        .font(.system(.title, design: .rounded, weight: .bold)).foregroundStyle(FoodLogStyle.ink)
                    Text("한 번의 방문이 나만의 가게 목록으로.").font(.subheadline).foregroundStyle(.secondary)
                    JournalSectionHeading(title: "저장한 가게", detail: "\(places.count)곳")
                    if places.isEmpty {
                        JournalEmptyView(title: "기억하고 싶은 가게부터", message: "이름만으로 등록할 수 있어요. 자동 감지를 켤 때 가게 위치를 추가해 주세요.", systemImage: "fork.knife")
                    } else {
                        ForEach(places) { place in
                            NavigationLink { RestaurantDetailView(place: place) } label: {
                                HStack(alignment: .top, spacing: 16) {
                                    Image(systemName: "storefront")
                                        .font(.title2.weight(.light)).foregroundStyle(FoodLogStyle.forest)
                                        .frame(width: 48, height: 54).background(FoodLogStyle.sage, in: RoundedRectangle(cornerRadius: 14))
                                    VStack(alignment: .leading, spacing: 8) {
                                        Text(place.name).font(.headline).foregroundStyle(FoodLogStyle.ink)
                                        Text(place.address.isEmpty ? "주소 미등록" : place.address).font(.subheadline).foregroundStyle(.secondary)
                                        if place.monitoringEnabled { JournalBadge(title: "감지 희망 가게", systemImage: "location") }
                                    }.frame(maxWidth: .infinity, alignment: .leading)
                                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                                }.journalCard()
                            }.buttonStyle(.plain).accessibilityIdentifier(place.name)
                        }
                    }
                }.frame(maxWidth: 720).padding(20).frame(maxWidth: .infinity)
            }
            .background(FoodLogStyle.page)
            .navigationTitle("나의 가게").navigationBarTitleDisplayMode(.inline)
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
    @State private var searching = false
    @State private var editing = false
    @State private var adding = false
    @State private var deleting = false
    init(place: Restaurant) {
        self.place = place
        let id = place.id
        _visits = Query(filter: #Predicate<Visit> { $0.restaurantID == id }, sort: \Visit.visitedAt, order: .reverse)
    }
    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Text(place.name).font(.title.bold()).foregroundStyle(FoodLogStyle.ink)
                    if visits.contains(where: { $0.source == "simulation" }) {
                        JournalBadge(title: "모의 기록 포함", systemImage: "testtube.2", pending: true)
                    }
                    if !place.address.isEmpty { Text(place.address).font(.subheadline).foregroundStyle(.secondary) }
                    if let latest = visits.first, !latest.memo.isEmpty {
                        Text("최근 나의 기록").font(.caption.weight(.semibold)).foregroundStyle(FoodLogStyle.forest)
                        Text(latest.memo).font(.subheadline).foregroundStyle(FoodLogStyle.ink).lineLimit(3)
                    }
                }.padding(.vertical, 12)
                LabeledContent("확정 방문", value: "\(visits.count)회")
                if let latest = visits.first { LabeledContent("지난 방문", value: latest.formatted(.dateTime.year().month(.abbreviated).day())) }
                Button { adding = true } label: { Label("방문 기록 추가", systemImage: "plus.circle.fill").font(.headline).padding(.vertical, 6) }
            }
            Section("이곳에서의 기억") {
                if visits.isEmpty { Text("아직 확정한 방문이 없어요.").foregroundStyle(.secondary) }
                ForEach(visits) { visit in NavigationLink { VisitDetailView(visit: visit) } label: { VisitRow(visit: visit, name: place.name) } }
            }
            Section("외부 가게 정보") {
                Button("네이버 가게 정보 조회", systemImage: "magnifyingglass") { searching = true }
                Link("네이버에서 리뷰·정보 찾아보기", destination: naverSearchURL(place.name + " " + place.address))
            }
            Section {
                Toggle("이 가게 자동 감지", isOn: Binding(get: { place.monitoringEnabled }, set: { detection.chooseRestaurant($0 ? place.id : nil) }))
                    .disabled(place.latitude == nil || place.longitude == nil)
                Text(detection.monitoringStatus).font(.caption).foregroundStyle(.secondary)
            } header: { Text("방문을 기억하는 방법") } footer: {
                Text("현재 한 곳만 선택할 수 있어요. 다른 가게를 켜면 이전 가게 감지를 끕니다. 좌표와 위치 권한이 필요해요.")
            }
            Section { Button("가게 삭제", role: .destructive) { deleting = true } }
        }
        .journalForm()
        .navigationTitle("가게 이야기").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("가게 수정") { editing = true } }
        .sheet(isPresented: $searching) { PlaceSearchView(query: place.name) }
        .sheet(isPresented: $editing) { RestaurantEditor(place: place) }
        .sheet(isPresented: $adding) { VisitEditor(restaurantID: place.id) }
        .confirmationDialog("가게와 연결된 방문 \(visits.count)개, 방문 후보를 삭제할까요?", isPresented: $deleting, titleVisibility: .visible) {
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
        List {
            Section {
                VStack(alignment: .leading, spacing: 16) {
                    JournalBadge(title: "나의 식사 기록", systemImage: "book.closed")
                    Text(places.first(where: { $0.id == visit.restaurantID })?.name ?? "삭제된 가게")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold)).foregroundStyle(FoodLogStyle.ink)
                    Label(visit.formatted(.dateTime.year().month(.wide).day().hour().minute()), systemImage: "calendar").font(.subheadline).foregroundStyle(.secondary)
                    if visit.source == "simulation" { JournalBadge(title: "모의 감지로 만든 테스트 기록", systemImage: "testtube.2", pending: true) }
                    else if visit.source == "geofence" { Text("방문 후보를 직접 확인한 기록").font(.caption).foregroundStyle(.secondary) }
                }.padding(.vertical, 12)
            }
            if !photos.isEmpty {
                Section("음식 사진") {
                    VisitPhotoStrip(photos: photos.map { VisitPhotoDraft(id: $0.id, data: $0.data) })
                }
            }
            if !visit.memo.isEmpty { Section("이날의 메모") { Text(visit.memo).font(.body).lineSpacing(6).padding(.vertical, 8).textSelection(.enabled) } }
            Section { Button("방문 기록 삭제", role: .destructive) { deleting = true } }
        }
        .journalForm()
        .navigationTitle("방문 기록").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("기록 수정") { editing = true } }
        .sheet(isPresented: $editing) { VisitEditor(visit: visit) }
        .confirmationDialog("이 방문 기록을 삭제할까요?", isPresented: $deleting, titleVisibility: .visible) {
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
                    Text("빠뜨린 한 끼가 있나요?").font(.system(.title, design: .rounded, weight: .bold)).foregroundStyle(FoodLogStyle.ink)
                    Text("근처에서 감지된 가게를 모았어요.\n직접 확인한 방문만 기록에 담겨요.").font(.subheadline).foregroundStyle(.secondary)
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
    @State private var confirming = false
    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 16) {
                    JournalBadge(title: candidate.isSimulated ? "모의 방문 후보" : "아직 확정하지 않은 방문", systemImage: "location", pending: true)
                    Text(places.first(where: { $0.id == candidate.proposedRestaurantID })?.name ?? "삭제된 가게")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold)).foregroundStyle(FoodLogStyle.ink)
                    Text(candidate.isSimulated ? "모의 이벤트로 만든 테스트 후보예요." : "이 가게 근처에서 진입 이벤트가 있었어요. 실제 방문 여부는 직접 확인해 주세요.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }.padding(.vertical, 12)
                LabeledContent("감지 시각", value: candidate.detectedAt.formatted(date: .abbreviated, time: .shortened))
                Text("감지 시각은 실제 입장 시각과 다를 수 있어요.").font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Button { confirming = true } label: {
                    Label("방문했어요 · 기록 확인", systemImage: "checkmark.circle.fill").font(.headline).padding(.vertical, 8)
                }.disabled(candidate.status != "pending")
                Button("다른 가게예요") { confirming = true }.disabled(candidate.status != "pending")
                Button("나중에 확인") { dismiss() }
            } header: { Text("다녀온 곳인가요?") }
            Section {
                Button("지나갔어요", role: .destructive) {
                    do { try store.dismiss(candidateID: candidate.id); detection.cancelNotification(candidateID: candidate.id); dismiss() }
                    catch { detection.errorMessage = "후보를 처리하지 못했어요." }
                }.disabled(candidate.status != "pending")
            }
            if candidate.status != "pending" { Text("이미 처리한 후보예요.") }
        }
        .journalForm()
        .navigationTitle("방문 확인").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $confirming) { VisitEditor(candidate: candidate, onSaved: { dismiss() }) }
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
                    else { ContentUnavailableView("이미 처리한 후보예요", systemImage: "checkmark.circle", description: Text("기록이 삭제되었거나 후보 보관 기간이 지났어요.")) }
                } else { ContentUnavailableView("후보를 찾을 수 없어요", systemImage: "tray", description: Text("삭제되었거나 보관 기간이 지난 후보예요.")) }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } } }
        }
    }
}
