import Foundation
import WatchConnectivity

/// Keeps the last week of moods the same on the iPhone and the watch. Each side sends what
/// it has, and for every day the most recent change wins. Nothing goes over the internet.
final class DeviceSync: NSObject, WCSessionDelegate {
    private let store: MoodStore
    var onReceive: (() -> Void)?

    init(store: MoodStore) {
        self.store = store
        super.init()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func push() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        #if os(iOS)
        guard WCSession.default.isPaired, WCSession.default.isWatchAppInstalled else { return }
        #endif
        try? WCSession.default.updateApplicationContext(["days": store.recentDays()])
    }

    private func receive(_ context: [String: Any]) {
        guard let days = context["days"] as? [String: Any] else { return }
        DispatchQueue.main.async {
            if self.store.merge(days) { self.onReceive?() }
        }
    }

    func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        receive(context)
    }

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState,
                 error: Error?) {
        receive(session.receivedApplicationContext)
        DispatchQueue.main.async { self.push() }
    }

    #if os(iOS)
    func sessionWatchStateDidChange(_ session: WCSession) {
        DispatchQueue.main.async { self.push() }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    // The person switched to another watch.
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    #endif
}
