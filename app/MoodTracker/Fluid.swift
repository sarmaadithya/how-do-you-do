import SwiftUI

/// The soft moving colour behind every screen.
struct FluidBackground: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    let moods: [Mood]
    @State private var flow: ColorFlow

    init(moods: [Mood]) {
        self.moods = moods
        _flow = State(initialValue: ColorFlow(moods))
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { context in
            FluidMesh(colors: flow.colors(at: context.date),
                      time: reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate * 0.6)
        }
        .opacity(colorScheme == .dark ? 0.26 : 0.36)
        .background(Color(.systemBackground))
        .ignoresSafeArea()
        .onChange(of: moods) { old, new in flow.change(from: old, to: new) }
    }
}

/// The big drop. It slowly fills with the colours of the chosen moods.
struct MoodOrb: View {
    let moods: [Mood]
    let prompt: String

    var body: some View {
        ZStack {
            LiquidDrop(moods: moods)
            Text(moods.isEmpty ? prompt : moods.names)
                .font(.system(.title3, design: .rounded, weight: .semibold))
                .multilineTextAlignment(.center)
                .lineLimit(5)
                .minimumScaleFactor(0.6)
                .foregroundStyle(.black.opacity(0.8))
                .padding(26)
                .id(moods)
                .transition(.blurReplace)
        }
        .animation(.smooth(duration: 0.9), value: moods)
        .accessibilityElement(children: .combine)
    }
}
