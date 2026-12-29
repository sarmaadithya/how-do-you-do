import SwiftUI

/// The moods of a period as bands that fade into each other. The whole area is 100% of
/// the logged days, and each band covers exactly its mood's share.
struct ColourStack: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let bands: [Band]

    struct Band: Equatable, Identifiable {
        let mood: Mood
        let top: Double
        let bottom: Double
        var id: Mood { mood }
        var share: Double { bottom - top }
        var middle: Double { (top + bottom) / 2 }
    }

    /// Bands keep the order of the ring, so the picture stays recognisable over time.
    init(stats: [MoodStat]) {
        var top = 0.0
        bands = Mood.allCases.compactMap { mood in
            guard let share = stats.first(where: { $0.mood == mood })?.share, share > 0 else { return nil }
            defer { top += share }
            return Band(mood: mood, top: top, bottom: top + share)
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            let time = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
            let rows = rows(at: time)
            MeshGradient(width: Self.columns, height: rows.count,
                         points: rows.flatMap(\.points),
                         colors: rows.flatMap { Array(repeating: $0.color, count: Self.columns) })
        }
    }

    private struct Row {
        let points: [SIMD2<Float>]
        let color: Color
    }

    /// Two rows per band: where its pure colour starts and where it ends. In between, the mesh
    /// fades. A fade is centred on the border and takes as much from one band as from the
    /// other. Each border is one full wave, as much up as down. So the areas stay true.
    private func rows(at time: Double) -> [Row] {
        guard let last = bands.last else { return [] }
        let fades = zip(bands, bands.dropFirst()).map { min($0.share, $1.share) * 0.42 }
        return bands.enumerated().flatMap { index, band -> [Row] in
            let isLast = band == last
            let above = index == 0 ? 0 : fades[index - 1]
            let below = isLast ? 0 : fades[index]
            return [
                row(band.top + above, ripple: ripple(index - 1, above, time), band.mood),
                row(isLast ? 1 : band.bottom - below, ripple: ripple(index, below, time), band.mood),
            ]
        }
    }

    /// Points across the screen, enough for a smooth wave.
    private static let columns = 11

    private struct Ripple {
        let size: Double
        let phase: Double
    }

    private func ripple(_ border: Int, _ fade: Double, _ time: Double) -> Ripple {
        Ripple(size: min(fade * 0.4, 0.022), phase: time * 0.45 + Double(border) * 0.8)
    }

    private func row(_ y: Double, ripple: Ripple, _ mood: Mood) -> Row {
        let points = (0..<Self.columns).map { column in
            let x = Double(column) / Double(Self.columns - 1)
            return SIMD2(Float(x), Float(y + ripple.size * sin(x * 2 * .pi + ripple.phase)))
        }
        return Row(points: points, color: mood.color)
    }
}

/// Full-screen picture of who you were, in colours. Tap to hide everything but the picture.
struct ColoursView: View {
    /// A short month's worth of days, so missing a few doesn't matter.
    static let daysNeeded = 28

    @Environment(MoodStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var from: Day
    @State private var to: Day
    @State private var isPickingDates = false
    @State private var showsControls = true

    init(store: MoodStore) {
        let latest = Self.latestStart(before: store.today)
        _from = State(initialValue: min(store.firstLoggedDay ?? latest, latest))
        _to = State(initialValue: store.today)
    }

    var body: some View {
        let isUnlocked = store.entries.count >= Self.daysNeeded
        let stats = isUnlocked ? store.stats(in: from...to) : Self.example
        let stack = ColourStack(stats: stats)
        ZStack {
            if stats.isEmpty {
                FluidBackground(moods: [])
                Text("No moods logged between these dates")
                    .font(.system(.title3, design: .rounded, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .padding(40)
            } else {
                stack
                    .id(stats.map(\.share))
                    .transition(.opacity)
                    .accessibilityHidden(true)
                if isUnlocked, showsControls { labels(stack.bands).transition(.opacity) }
            }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture {
            guard isUnlocked else { return }
            withAnimation(.smooth) { showsControls.toggle() }
        }
        .gesture(DragGesture(minimumDistance: 40).onEnded { drag in
            // Swipe down to close.
            if drag.translation.height > max(80, abs(drag.translation.width)) { dismiss() }
        })
        .overlay { if !isUnlocked { locked } }
        .overlay(alignment: .topTrailing) {
            if showsControls {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.headline).frame(width: 32, height: 32)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel("Close")
                .padding(.trailing, 20)
                .padding(.top, 8)
                .transition(.opacity)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if isUnlocked, showsControls {
                Button { isPickingDates = true } label: {
                    Label(rangeText, systemImage: "calendar")
                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                        .padding(.vertical, 5)
                }
                .buttonStyle(.glass)
                .accessibilityHint("Changes the dates")
                .padding(.trailing, 20)
                .padding(.bottom, 8)
                .transition(.opacity)
            }
        }
        .statusBarHidden(!showsControls)
        .persistentSystemOverlays(showsControls ? .automatic : .hidden)
        .sheet(isPresented: $isPickingDates) {
            RangePicker(from: $from, to: $to)
        }
    }

    private func labels(_ bands: [ColourStack.Band]) -> some View {
        GeometryReader { proxy in
            ForEach(bands) { band in
                // Thin bands have no room for text. Their numbers are in Stats.
                if band.share >= 0.035 {
                    HStack(spacing: 6) {
                        Text(band.mood.name)
                        Text(band.share, format: .percent.precision(.fractionLength(0)))
                            .fontWeight(.bold)
                    }
                    .font(.system(.subheadline, design: .rounded, weight: .medium))
                    .foregroundStyle(.black.opacity(0.72))
                    .fixedSize()
                    .frame(height: 20)
                    // Keep clear of the status bar and the home indicator.
                    .offset(x: 24, y: min(max(band.middle * proxy.size.height, 74),
                                          proxy.size.height - 48) - 10)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var locked: some View {
        VStack(spacing: 10) {
            Text("Your colours need a month")
                .font(.system(.title3, design: .rounded, weight: .bold))
            Text("This is an example. Yours appears once you've logged \(Self.daysNeeded) days.")
                .foregroundStyle(.secondary)
            ProgressView(value: Double(store.entries.count), total: Double(Self.daysNeeded))
                .padding(.top, 6)
            Text("\(store.entries.count) of \(Self.daysNeeded) days")
                .font(.footnote.weight(.medium))
                .monospacedDigit()
        }
        .font(.system(.body, design: .rounded))
        .multilineTextAlignment(.center)
        .glassCard(padding: 22)
        .padding(.horizontal, 36)
    }

    private var rangeText: String {
        (from.date..<max(to.date, from.date)).formatted(.interval.day().month(.abbreviated).year())
    }

    /// The last start date that still leaves a full month up to the given day.
    static func latestStart(before day: Day) -> Day {
        let date = Day.calendar.date(byAdding: .month, value: -1, to: day.date) ?? day.date
        return Day(date).adding(days: 1)
    }

    /// The first end date that makes a full month from the given day.
    static func earliestEnd(after day: Day) -> Day {
        let date = Day.calendar.date(byAdding: .month, value: 1, to: day.date) ?? day.date
        return Day(date).adding(days: -1)
    }

    static let example: [MoodStat] = [
        (Mood.excited, 0.16), (.happy, 0.24), (.calm, 0.2), (.meh, 0.08),
        (.tired, 0.12), (.anxious, 0.08), (.stressed, 0.07), (.sad, 0.05),
    ].map { MoodStat(mood: $0.0, daysFelt: 1, share: $0.1) }
}

/// From and to, never less than a month apart.
struct RangePicker: View {
    @Environment(MoodStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Binding var from: Day
    @Binding var to: Day

    var body: some View {
        let latest = ColoursView.latestStart(before: store.today)
        let earliestEnd = min(ColoursView.earliestEnd(after: from), store.today)
        NavigationStack {
            VStack(spacing: 14) {
                DatePicker("From", selection: date($from), in: ...latest.date, displayedComponents: .date)
                DatePicker("To", selection: date($to), in: earliestEnd.date...store.today.date,
                           displayedComponents: .date)
                Text("At least one month, and as long as you like.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("Use everything") {
                    withAnimation(.smooth) {
                        from = min(store.firstLoggedDay ?? latest, latest)
                        to = store.today
                    }
                }
                .buttonStyle(.glass)
                Spacer(minLength: 0)
            }
            .padding(20)
            .navigationTitle("Dates")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.height(300)])
        .onChange(of: from) {
            // Moving the start later pushes the end along to keep a full month.
            to = min(max(to, ColoursView.earliestEnd(after: from)), store.today)
        }
    }

    private func date(_ day: Binding<Day>) -> Binding<Date> {
        Binding { day.wrappedValue.date } set: { date in
            withAnimation(.smooth(duration: 0.8)) { day.wrappedValue = Day(date) }
        }
    }
}
