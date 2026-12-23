import AppIntents
import BackgroundTasks
import SwiftUI
import UserNotifications

@main
struct GLPcompareApp: App {
    @UIApplicationDelegateAdaptor(Delegate.self) private var delegate
    @StateObject private var book = PriceBook()
    @StateObject private var plan = MyPlan.shared
    @StateObject private var router = Router.shared
    @Environment(\.scenePhase) private var phase
    private static let refresh = "co.glpcompare.app.refresh"

    var body: some Scene {
        WindowGroup {
            Root().environmentObject(book).environmentObject(plan).environmentObject(router).tint(Color.brand)
                .task {
                    if plan.firstOpen() { Count.add(.firstOpen) }
                    await look()
                }
        }
        .onChange(of: phase) { _, now in
            if now == .active { Task { await look() } }
            if now == .background {
                let request = BGAppRefreshTaskRequest(identifier: GLPcompareApp.refresh)
                request.earliestBeginDate = Date().addingTimeInterval(20 * 3600)
                try? BGTaskScheduler.shared.submit(request)
            }
        }
        .backgroundTask(.appRefresh(GLPcompareApp.refresh)) {
            await book.refresh(force: true)
            await plan.compare(lowest: lowest(), inBackground: true)
        }
    }

    @MainActor private func look() async {
        await book.refresh()
        await plan.compare(lowest: lowest(), inBackground: false)
    }

    @MainActor private func lowest() -> Double? { plan.profile.flatMap { book.lowest($0.need) } }
}

enum Tab: String { case refill, compare, spending, settings }

@MainActor
final class Router: ObservableObject {
    static let shared = Router()
    @Published var tab: Tab = Launch.value("-tab").flatMap(Tab.init) ?? .refill
}

struct Root: View {
    @EnvironmentObject private var plan: MyPlan
    @EnvironmentObject private var router: Router

    var body: some View {
        if let profile = plan.profile {
            TabView(selection: $router.tab) {
                RefillView(profile: profile).tabItem { Label("Refill", systemImage: "calendar") }.tag(Tab.refill)
                CompareView(start: profile.need).tabItem { Label("Compare", systemImage: "list.number") }.tag(Tab.compare)
                SpendingView(profile: profile).tabItem { Label("Spending", systemImage: "chart.bar") }.tag(Tab.spending)
                SettingsView(profile: profile).tabItem { Label("Settings", systemImage: "gearshape") }.tag(Tab.settings)
            }
        } else {
            SetupView()
        }
    }
}

/// A tapped reminder opens the refill screen, and one that arrives while the app is open is shown.
final class Delegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .sound] }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        await MainActor.run {
            Router.shared.tab = .refill
            Count.add(.reminderOpened)
        }
    }
}

/// "When is my next refill in GLPcompare", for Siri, Spotlight and Shortcuts.
struct NextRefill: AppIntent {
    static var title: LocalizedStringResource = "When is my next refill?"
    static var description = IntentDescription("Says when your next refill is due.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let next = MyPlan.shared.profile?.nextRefill else { return .result(dialog: "You have not added a refill date yet.") }
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: Date()), to: calendar.startOfDay(for: next)).day ?? 0
        let day = next.formatted(.dateTime.weekday(.wide).month(.wide).day())
        if days < 0 { return .result(dialog: "Your refill was due on \(day).") }
        return .result(dialog: days == 0 ? "Your refill is due today." : "Your refill is due on \(day), in \(days) \(days == 1 ? "day" : "days").")
    }
}

struct Shortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: NextRefill(), phrases: ["When is my next refill in \(.applicationName)", "Next refill in \(.applicationName)"], shortTitle: "Next refill", systemImageName: "calendar")
    }
}
