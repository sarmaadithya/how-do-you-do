import SwiftUI

@main
struct WatchMoodApp: App {
    @State private var store: MoodStore
    @Environment(\.scenePhase) private var scenePhase
    private let sync: DeviceSync

    init() {
        let store = MoodStore()
        let sync = DeviceSync(store: store)
        store.onChange = { sync.push() }
        _store = State(initialValue: store)
        self.sync = sync
    }

    var body: some Scene {
        WindowGroup {
            WatchRing().environment(store)
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            store.refreshToday()
            sync.push()
        }
    }
}

/// The ring from the iPhone, for a small screen. Turn the crown to a mood, then tap the drop
/// to add it or take it out. Tapping a dot moves straight to that mood.
struct WatchRing: View {
    @Environment(MoodStore.self) private var store
    @State private var crown = 0.0
    @FocusState private var isFocused: Bool

    private var mood: Mood {
        let count = Mood.allCases.count
        return Mood.allCases[((Int(crown.rounded()) % count) + count) % count]
    }

    var body: some View {
        let chosen = store.moods(on: store.today)
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let dot = side * 0.13
            let reach = CGSize(width: (proxy.size.width - dot * 1.5) / 2,
                               height: (proxy.size.height - dot * 1.5) / 2)
            ZStack {
                drop(chosen)
                    .frame(width: side - dot * 3.4, height: side - dot * 3.4)
                ForEach(Mood.allCases) { item in
                    self.dot(item, isInside: chosen.contains(item), size: dot)
                        .offset(x: cos(item.angle) * reach.width, y: sin(item.angle) * reach.height)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .padding(2)
        .focusable()
        .focused($isFocused)
        .digitalCrownRotation($crown, from: 0, through: Double(Mood.allCases.count), by: 1,
                              sensitivity: .low, isContinuous: true, isHapticFeedbackEnabled: true)
        .onAppear { isFocused = true }
    }

    private func drop(_ chosen: [Mood]) -> some View {
        let isInside = chosen.contains(mood)
        return Button {
            withAnimation(.smooth(duration: 0.6)) { store.toggle(mood, on: store.today) }
        } label: {
            LiquidDrop(moods: chosen)
                .overlay {
                    VStack(spacing: 1) {
                        Text(mood.name)
                            .font(.system(.headline, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text(isInside ? "Take out" : "Add")
                            .font(.system(.caption2, design: .rounded))
                            .opacity(0.7)
                    }
                    .foregroundStyle(.black.opacity(0.85))
                    .padding(.horizontal, 10)
                    .id(mood)
                    .transition(.blurReplace)
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .animation(.smooth(duration: 0.25), value: mood)
        .sensoryFeedback(.success, trigger: chosen)
        .accessibilityLabel(isInside ? "Take out \(mood.name)" : "Add \(mood.name)")
    }

    private func dot(_ item: Mood, isInside: Bool, size: CGFloat) -> some View {
        Button {
            withAnimation(.smooth) { crown = Double(Mood.allCases.firstIndex(of: item) ?? 0) }
        } label: {
            Circle()
                .fill(item.color.opacity(isInside ? 0.15 : 1))
                .overlay {
                    // An empty outline means the mood is in the drop.
                    if isInside {
                        Circle().strokeBorder(item.color, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                    }
                }
                .frame(width: size, height: size)
                .scaleEffect(item == mood ? 1.45 : 1)
                .contentShape(Circle().inset(by: -5))
        }
        .buttonStyle(.plain)
        .animation(.spring(duration: 0.3, bounce: 0.4), value: mood)
        .accessibilityLabel(isInside ? "\(item.name), added" : item.name)
    }
}
