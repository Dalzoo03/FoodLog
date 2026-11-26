import SwiftUI
import SwiftData

@MainActor final class AppDelegate: NSObject, UIApplicationDelegate, ObservableObject {
    @Published var store: DiaryStore?
    @Published var detection: GeofenceService?
    @Published var startupError: String?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        bootstrap()
        return true
    }
    func bootstrap() {
        guard store == nil else { return }
        do {
            let store = DiaryStore(container: try FoodLogData.container())
            self.store = store
            self.detection = GeofenceService(store: store)
            startupError = nil
        } catch {
            startupError = "기록 저장소를 열지 못했어요. 기존 데이터는 삭제하지 않았어요. 앱을 다시 열거나 아래 버튼으로 재시도해 주세요."
        }
    }
}

@main struct FoodLogApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    var body: some Scene {
        WindowGroup {
            if let store = delegate.store, let detection = delegate.detection {
                DiaryRootView()
                    .environment(store).environment(detection)
                    .modelContainer(store.container).modelContext(store.context)
                    .tint(FoodLogStyle.forest)
            } else {
                ContentUnavailableView {
                    Label("기록을 열 수 없어요", systemImage: "externaldrive.badge.exclamationmark")
                } description: { Text(delegate.startupError ?? "저장소 준비 중") }
                actions: { Button("다시 시도") { delegate.bootstrap() } }
            }
        }
    }
}
