import SwiftUI
import UserNotifications

/// A quiet nudge on the first of each month to export. Off until someone turns it on.
enum ExportReminder {
    /// Set when the reminder is tapped, so the app opens on the export panel.
    static let tappedKey = "opensExport"
    static let isOnKey = "remindsMonthly"
    private static let id = "monthly-export"

    enum Outcome { case on, notAllowed, failed }

    static func turnOn() async -> Outcome {
        let center = UNUserNotificationCenter.current()
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        guard await isAllowed() else { return .notAllowed }
        let content = UNMutableNotificationContent()
        content.title = "Keep your moods safe"
        content.body = "A new month. Export your days to Excel, so you always have a copy."
        content.sound = .default
        content.interruptionLevel = .passive
        let firstOfMonth = DateComponents(day: 1, hour: 11)
        let trigger = UNCalendarNotificationTrigger(dateMatching: firstOfMonth, repeats: true)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        // Right after permission is given, iOS can still refuse the first try.
        for _ in 0..<4 {
            do {
                try await center.add(request)
                return .on
            } catch {
                NSLog("MOODREM add failed: \(error)")
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
        return .failed
    }

    static func turnOff() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }

    static func isAllowed() async -> Bool {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        return status == .authorized || status == .provisional
    }
}

/// Opens the export panel when the reminder is tapped. iOS wants its answer on the main
/// thread, so these use completion handlers and not async functions.
final class ReminderDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        DispatchQueue.main.async {
            UserDefaults.standard.set(true, forKey: ExportReminder.tappedKey)
            done()
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        DispatchQueue.main.async { done(.banner) }
    }
}

/// The switch in the export panel.
struct ReminderToggle: View {
    @AppStorage(ExportReminder.isOnKey) private var isOn = false
    @Environment(\.openURL) private var openURL
    @State private var isBlocked = false

    var body: some View {
        Toggle("Remind me every month", isOn: Binding { isOn } set: { change(to: $0) })
            .font(.system(.subheadline, design: .rounded))
            .padding(.horizontal, 14)
            .task {
                // Notifications may have been switched off in Settings since.
                if isOn, await !ExportReminder.isAllowed() { isOn = false }
            }
            .alert("Notifications are off", isPresented: $isBlocked) {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
                Button("Not now", role: .cancel) {}
            } message: {
                Text("Allow notifications for this app to get the monthly reminder.")
            }
    }

    private func change(to wanted: Bool) {
        isOn = wanted
        guard wanted else { return ExportReminder.turnOff() }
        Task {
            let outcome = await ExportReminder.turnOn()
            if outcome != .on { isOn = false }
            if outcome == .notAllowed { isBlocked = true }
        }
    }
}
