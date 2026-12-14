import SwiftUI
import Foundation
import CoreLocation

// Response-only values: never inserted into SwiftData or copied into Restaurant.
struct SearchPlace: Decodable, Identifiable {
    let id: String
    let name: String
    let address: String
    let category: String
    let latitude: Double
    let longitude: Double
    let link: String
    var originalURL: URL? {
        guard let url = URL(string: link), ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil else { return nil }
        return url
    }
}
struct PlaceSearchResponse: Decodable { let places: [SearchPlace] }

// Public-data (공공데이터) record: the only search source allowed to prefill a Restaurant.
struct PublicPlace: Decodable, Identifiable, Equatable {
    let id: String
    let source: String?
    let districtCode: String?
    let managementId: String?
    let name: String
    let address: String?
    let category: String?
    let latitude: Double?
    let longitude: Double?
    let businessStatus: String?
    let sourceUpdatedAt: String?
    /// Present only when the search sent the user's location (`lat`/`lon`).
    var distanceMeters: Int? = nil
    var distanceText: String? { distanceMeters.map(formatDistance) }
    var validCoordinate: (latitude: Double, longitude: Double)? {
        guard let latitude, let longitude, latitude.isFinite, longitude.isFinite,
              (-90...90).contains(latitude), (-180...180).contains(longitude) else { return nil }
        return (latitude, longitude)
    }
}
/// "320m" under 1 km, "1.4km" up to 10 km, "23km" beyond.
func formatDistance(_ meters: Int) -> String {
    let m = max(0, meters)
    if m < 1000 { return "\(m)m" }
    let km = Double(m) / 1000
    return km < 10 ? String(format: "%.1fkm", km) : "\(Int(km.rounded()))km"
}
struct PublicPlaceResponse: Decodable { let places: [PublicPlace] }
struct PlaceSearchFailure: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

struct PlaceSearchClient {
    let baseURL: URL?
    let session: URLSession
    static let live: Self = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil; configuration.httpCookieStorage = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 12
        var url = (Bundle.main.object(forInfoDictionaryKey: "FoodLogSearchBaseURL") as? String).flatMap(URL.init(string:))
        #if DEBUG
        // Env var (Xcode scheme) → Info.plist FoodLogSearchBaseURL (e.g. http://192.168.0.12:8787 for device QA
        // with `--foodlog.allow-lan=true --server.address=0.0.0.0`) → localhost on the simulator.
        if let env = ProcessInfo.processInfo.environment["FOODLOG_SEARCH_BASE_URL"] { url = URL(string: env) }
        #if targetEnvironment(simulator)
        if url == nil { url = URL(string: "http://localhost:8787") }
        #endif
        #else
        if url?.scheme != "https" { url = nil }
        #endif
        return Self(baseURL: url, session: URLSession(configuration: configuration))
    }()
    /// Plain HTTP only to loopback; DEBUG builds also allow LAN hosts for device QA. Release stays https-only otherwise.
    static func allowsInsecureHost(_ host: String?, debug: Bool = isDebugBuild) -> Bool {
        guard let host = host?.lowercased() else { return false }
        if ["localhost", "127.0.0.1", "::1"].contains(host) { return true }
        guard debug else { return false }
        if host.hasSuffix(".local") { return true }
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4, parts.allSatisfy({ UInt8($0) != nil }) else { return false }
        return parts[0] == "10" || (parts[0] == "192" && parts[1] == "168")
    }
    #if DEBUG
    static let isDebugBuild = true
    #else
    static let isDebugBuild = false
    #endif
    static func request(query: String, baseURL: URL?, path: String = "places", extraItems: [URLQueryItem] = []) throws -> URLRequest {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...100).contains(text.count) else { throw PlaceSearchFailure(message: "검색어를 1~100자로 입력해 주세요.") }
        guard let baseURL else { throw PlaceSearchFailure(message: "지금은 검색을 사용할 수 없어요. 직접 기록은 계속 사용할 수 있어요.") }
        guard baseURL.scheme == "https" || (baseURL.scheme == "http" && allowsInsecureHost(baseURL.host)) else {
            throw PlaceSearchFailure(message: "검색 서비스에 안전하게 연결하지 못했어요.")
        }
        var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "q", value: text)] + extraItems
        var request = URLRequest(url: components.url!, cachePolicy: .reloadIgnoringLocalCacheData)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }
    static func publicRequest(query: String, baseURL: URL?, latitude: Double? = nil, longitude: Double? = nil) throws -> URLRequest {
        var items: [URLQueryItem] = []
        // The server rejects half a pair, so send location only as a valid pair.
        if let latitude, let longitude, (-90...90).contains(latitude), (-180...180).contains(longitude) {
            items = [URLQueryItem(name: "lat", value: String(latitude)), URLQueryItem(name: "lon", value: String(longitude))]
        }
        return try request(query: query, baseURL: baseURL, path: "public-places", extraItems: items)
    }
    private func fetch(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse, response.statusCode == 200 else {
            throw PlaceSearchFailure(message: "검색을 완료하지 못했어요. 잠시 후 다시 시도해 주세요.")
        }
        return data
    }
    func searchPublic(_ query: String, latitude: Double? = nil, longitude: Double? = nil) async throws -> [PublicPlace] {
        let data = try await fetch(Self.publicRequest(query: query, baseURL: baseURL, latitude: latitude, longitude: longitude))
        return try JSONDecoder().decode(PublicPlaceResponse.self, from: data).places.filter { !$0.name.isEmpty }
    }
    static func nearbyRequest(latitude: Double, longitude: Double, radiusMeters: Int, limit: Int, baseURL: URL?) throws -> URLRequest {
        guard let baseURL else { throw PlaceSearchFailure(message: "지금은 검색을 사용할 수 없어요. 저장한 가게에서 골라 주세요.") }
        guard baseURL.scheme == "https" || (baseURL.scheme == "http" && allowsInsecureHost(baseURL.host)) else {
            throw PlaceSearchFailure(message: "검색 서비스에 안전하게 연결하지 못했어요.")
        }
        guard (-90...90).contains(latitude), (-180...180).contains(longitude) else { throw PlaceSearchFailure(message: "위치가 올바르지 않아요.") }
        var components = URLComponents(url: baseURL.appendingPathComponent("public-places/nearby"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "lat", value: String(latitude)), URLQueryItem(name: "lon", value: String(longitude)),
                                 URLQueryItem(name: "radiusMeters", value: String(min(500, max(30, radiusMeters)))),
                                 URLQueryItem(name: "limit", value: String(min(30, max(1, limit))))]
        var request = URLRequest(url: components.url!, cachePolicy: .reloadIgnoringLocalCacheData)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }
    /// Open public-data places around a finished stay, nearest first (auto visit matching).
    func searchNearby(latitude: Double, longitude: Double, radiusMeters: Int, limit: Int = 5) async throws -> [PublicPlace] {
        let data = try await fetch(Self.nearbyRequest(latitude: latitude, longitude: longitude, radiusMeters: radiusMeters, limit: limit, baseURL: baseURL))
        return try JSONDecoder().decode(PublicPlaceResponse.self, from: data).places.filter { !$0.name.isEmpty }
    }
    func search(_ query: String) async throws -> [SearchPlace] {
        let data = try await fetch(Self.request(query: query, baseURL: baseURL))
        return try JSONDecoder().decode(PlaceSearchResponse.self, from: data).places.filter {
            !$0.name.isEmpty && $0.latitude.isFinite && $0.longitude.isFinite
                && (-90...90).contains($0.latitude) && (-180...180).contains($0.longitude)
        }
    }
}

struct PlaceSearchView: View {
    let onUseOwnName: ((String) -> Void)?
    let onSelectPublicPlace: ((PublicPlace) -> Void)?
    @State private var query: String
    @State private var results: [SearchPlace] = []
    @State private var publicResults: [PublicPlace] = []
    @State private var publicError: String?
    @State private var loading = false
    @State private var error: String?
    @State private var searched = false
    @State private var publicSearched = false
    @State private var attempt = 0
    @State private var selection: SearchPlace?
    @State private var location = ForegroundMapLocation()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    init(query: String = "", onUseOwnName: ((String) -> Void)? = nil, onSelectPublicPlace: ((PublicPlace) -> Void)? = nil) {
        self.onUseOwnName = onUseOwnName
        self.onSelectPublicPlace = onSelectPublicPlace
        _query = State(initialValue: query)
    }
    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var searchKey: String { "\(trimmedQuery)\u{0}\(attempt)\u{0}\(phase == .active)\u{0}\(location.fixSequence)" }
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(FoodLogStyle.forest)
                                .accessibilityHidden(true)
                            TextField("가게명 또는 지역과 음식", text: $query)
                                .submitLabel(.search).onSubmit { attempt += 1 }
                                .accessibilityIdentifier("음식점 검색어")
                            if !query.isEmpty {
                                Button { query = "" } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                        .frame(width: 32, height: 32)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("검색어 지우기")
                            }
                            Button { attempt += 1 } label: {
                                Text("검색").font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14).frame(minHeight: 36)
                                    .background(FoodLogStyle.action, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .disabled(trimmedQuery.isEmpty || loading)
                            .opacity(trimmedQuery.isEmpty || loading ? 0.45 : 1)
                        }
                        .padding(.leading, 16).padding(.trailing, 6)
                        .frame(minHeight: 52)
                        .background(FoodLogStyle.card, in: Capsule())
                        .overlay { Capsule().strokeBorder(FoodLogStyle.forest.opacity(0.35), lineWidth: 1) }
                        Text("예: 성수 파스타, 가게 이름과 지점명").font(.caption).foregroundStyle(.secondary).padding(.leading, 6)
                    }

                    if loading {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("가게를 찾고 있어요").font(.subheadline).foregroundStyle(.secondary)
                        }.editorialCard()
                    }

                    if let error {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("검색을 불러오지 못했어요", systemImage: "exclamationmark.triangle")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(FoodLogStyle.ochre)
                            Text(error).font(.subheadline).foregroundStyle(.secondary)
                            Button("다시 검색", systemImage: "arrow.clockwise") { attempt += 1 }
                                .font(.subheadline.weight(.semibold)).foregroundStyle(FoodLogStyle.forest)
                        }.editorialCard()
                    }

                    if publicSearched || !publicResults.isEmpty {
                        EditorialSectionTitle(title: "저장 가능한 가게 · 공공데이터", accessibilityTitle: "저장 가능한 가게 후보 (공공데이터)")
                        if publicResults.isEmpty {
                            Text(publicError ?? "공공데이터에서 일치하는 가게를 찾지 못했어요. 아래에서 직접 등록할 수 있어요.")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        ForEach(publicResults) { place in
                            Button {
                                onSelectPublicPlace?(place); dismiss()
                            } label: {
                                HStack(alignment: .center, spacing: 12) {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(place.name).font(.headline).fontDesign(.serif).foregroundStyle(FoodLogStyle.ink)
                                        Label(place.address?.isEmpty == false ? place.address! : "주소 정보 없음", systemImage: "mappin.and.ellipse")
                                            .font(.subheadline).foregroundStyle(.secondary)
                                        HStack(spacing: 6) {
                                            if let distance = place.distanceText {
                                                Label(distance, systemImage: "location.fill")
                                                    .font(.caption.weight(.semibold)).foregroundStyle(FoodLogStyle.action)
                                                    .accessibilityLabel("현재 위치에서 \(distance)")
                                            }
                                            if let category = place.category, !category.isEmpty { EditorialTag(title: category) }
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    if onSelectPublicPlace != nil {
                                        Text("선택").font(.caption.weight(.semibold)).foregroundStyle(.white)
                                            .padding(.horizontal, 12).frame(minHeight: 32)
                                            .background(FoodLogStyle.action, in: Capsule())
                                            .accessibilityHidden(true)
                                    }
                                }.editorialCard()
                            }
                            .buttonStyle(.plain)
                            .disabled(onSelectPublicPlace == nil)
                            .accessibilityIdentifier("공공데이터 후보 \(place.id)")
                        }
                        Text("이름이 같은 가게가 여러 곳일 수 있어요. 주소를 확인하고 직접 선택해 주세요.")
                            .font(.caption).foregroundStyle(.secondary)
                    }

                    if !results.isEmpty {
                        EditorialSectionTitle(title: "네이버 참고 정보 · 임시 조회 (\(results.count)건)")
                        ForEach(results) { place in
                            Button { selection = place } label: {
                                HStack(alignment: .top, spacing: 12) {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(place.name).font(.headline).fontDesign(.serif).foregroundStyle(FoodLogStyle.ink)
                                        if !place.address.isEmpty {
                                            Text(place.address).font(.subheadline).foregroundStyle(.secondary)
                                        }
                                        if !place.category.isEmpty { EditorialTag(title: place.category) }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold)).foregroundStyle(.tertiary).padding(.top, 4)
                                }
                                .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                                .background(FoodLogStyle.paper, in: RoundedRectangle(cornerRadius: 20))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 20)
                                        .strokeBorder(FoodLogStyle.forest.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("검색 결과 \(place.id)")
                        }
                        Text("정보를 확인할 가게를 선택해 주세요. 결과는 이 화면에서 조회하며 내 기록에 자동 저장하지 않아요.")
                            .font(.caption).foregroundStyle(.secondary)
                    } else if searched && !loading && error == nil {
                        ContentUnavailableView(
                            "검색 결과가 없어요",
                            systemImage: "magnifyingglass",
                            description: Text("지역이나 지점명을 함께 입력하거나 아래에서 직접 기록 이름을 정해 보세요.")
                        ).editorialCard()
                    }

                    // Shown once the lookups for this query have answered, below every result.
                    if let onUseOwnName, !trimmedQuery.isEmpty, publicSearched, searched || error != nil || publicResults.isEmpty {
                        Button {
                            onUseOwnName(trimmedQuery); dismiss()
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "square.and.pencil").font(.body.weight(.semibold))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("찾는 가게가 없나요?").font(.caption).foregroundStyle(.secondary)
                                    Text("직접 등록하기").font(.subheadline.weight(.semibold))
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                            }
                            .foregroundStyle(FoodLogStyle.forest)
                            .editorialCard()
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("내 검색어 사용")
                    }
                }
                .padding(20)
            }
            .background(FoodLogStyle.page)
            .navigationTitle("음식점 검색").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } } }
            .onAppear { location.locate(requestPermission: false) } // only if already authorized; never prompts here
            .onDisappear { location.cancel() }
            // A location fix arriving after the first search re-runs it nearest-first.
            // Two independent lookups: public candidates (~10-30 ms) render as you type without waiting for NAVER.
            // Old results stay on screen until new ones arrive, so typing never blanks the list.
            .task(id: searchKey) {
                let text = trimmedQuery
                // New query: results stay visible, but "done" flags reset so 직접 등록하기 waits for this query's answers.
                publicSearched = false; publicError = nil
                guard phase == .active, !text.isEmpty else { publicResults = []; return }
                do {
                    try await Task.sleep(for: .milliseconds(200))
                    let here = location.coordinate
                    let found = try await PlaceSearchClient.live.searchPublic(text, latitude: here?.latitude, longitude: here?.longitude)
                    try Task.checkCancellation()
                    publicResults = found; publicError = nil; publicSearched = true
                } catch {
                    guard !Task.isCancelled else { return }
                    publicResults = []; publicSearched = true
                    publicError = "공공데이터 후보를 불러오지 못했어요. 직접 등록은 계속 사용할 수 있어요."
                }
            }
            .task(id: searchKey) {
                let text = trimmedQuery
                searched = false; error = nil
                guard phase == .active, !text.isEmpty else { results = []; selection = nil; loading = false; return }
                do {
                    try await Task.sleep(for: .milliseconds(200))
                    loading = true
                    // NAVER results are only shown; they never feed the public lookup or get stored.
                    let found = try await PlaceSearchClient.live.search(text)
                    try Task.checkCancellation()
                    results = found; error = nil; searched = true; loading = false
                    try await Task.sleep(for: .seconds(15 * 60))
                    try Task.checkCancellation()
                    results = []; selection = nil; searched = false
                } catch {
                    guard !Task.isCancelled else { return }
                    results = []; searched = true; loading = false
                    self.error = (error as? PlaceSearchFailure)?.message ?? "검색 서비스에 연결하지 못했어요. 잠시 후 다시 시도해 주세요."
                }
            }
            .sheet(item: $selection) { place in
                NavigationStack {
                    List {
                        Section {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(place.name).font(.title2.bold()).foregroundStyle(FoodLogStyle.ink)
                                if !place.category.isEmpty {
                                    JournalBadge(title: place.category, systemImage: "tag")
                                }
                                if !place.address.isEmpty {
                                    Label(place.address, systemImage: "mappin.and.ellipse")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 6)
                            if let url = place.originalURL { Link("업체 상세 링크 열기", destination: url) }
                            Link("네이버 검색에서 확인", destination: naverSearchURL(place.name + " " + place.address))
                        } header: { Text("외부 검색 정보") } footer: {
                            Text("검색 결과를 일시적으로 보여드려요. 내 기록과 별도로 관리하며, 다시 조회하면 정보가 달라질 수 있어요.")
                        }
                    }.journalForm()
                    .navigationTitle("가게 정보").navigationBarTitleDisplayMode(.inline)
                    .toolbar { Button("닫기") { selection = nil } }
                }
            }
        }
    }
}

func naverSearchURL(_ query: String) -> URL {
    var components = URLComponents(string: "https://search.naver.com/search.naver")!
    components.queryItems = [URLQueryItem(name: "query", value: query)]
    return components.url!
}
