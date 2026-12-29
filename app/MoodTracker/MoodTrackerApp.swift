import SwiftUI
import Combine
import UserNotifications
import WidgetKit

@main
struct MoodTrackerApp: App {
    @State private var store: MoodStore
    private let sync: DeviceSync
    private let reminderDelegate = ReminderDelegate()
    @AppStorage(ExportReminder.tappedKey) private var opensExport = false
    @State private var tab = AppTab.today
    @AppStorage("introVersion") private var introVersion = 0
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let store = MoodStore()
        let sync = DeviceSync(store: store)
        store.onChange = {
            WidgetCenter.shared.reloadAllTimelines()
            sync.push()
        }
        sync.onReceive = { WidgetCenter.shared.reloadAllTimelines() }
        _store = State(initialValue: store)
        self.sync = sync
        UNUserNotificationCenter.current().delegate = reminderDelegate
    }

    enum AppTab: String { case today, year, stats }

    var body: some Scene {
        WindowGroup {
            TabView(selection: $tab) {
                Tab("Today", systemImage: "drop.fill", value: AppTab.today) { TodayView() }
                Tab("Year", systemImage: "square.grid.3x3.fill", value: AppTab.year) { YearView() }
                Tab("Stats", systemImage: "chart.pie.fill", value: AppTab.stats) { StatsView() }
            }
            .tabBarMinimizeBehavior(.onScrollDown)
            // While the intro is up, VoiceOver should only see the intro.
            .accessibilityHidden(introVersion < IntroView.version)
            .overlay {
                if introVersion < IntroView.version {
                    IntroView {
                        withAnimation(.smooth(duration: 0.5)) { introVersion = IntroView.version }
                        tab = .today
                    }
                    .transition(.opacity)
                }
            }
            .environment(store)
            .onChange(of: opensExport, initial: true) { if opensExport { tab = .stats } }
            .onReceive(NotificationCenter.default
                .publisher(for: .NSCalendarDayChanged)
                .receive(on: RunLoop.main)) { _ in
                store.refreshToday()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            store.refreshToday()
            // A widget may have changed today's moods.
            store.reload()
            sync.push()
        }
    }
}
