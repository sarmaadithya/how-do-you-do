import AppIntents
import SwiftUI
import WidgetKit

@main
struct MoodWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        CalendarWidget()
    }
}

struct MoodEntry: TimelineEntry {
    let date: Date
    let store: MoodStore
    var today: Day { Day(date) }
}

struct MoodProvider: TimelineProvider {
    func placeholder(in context: Context) -> MoodEntry { MoodEntry(date: .now, store: MoodStore()) }

    func getSnapshot(in context: Context, completion: @escaping (MoodEntry) -> Void) {
        completion(MoodEntry(date: .now, store: MoodStore()))
    }

    /// One entry for now and one for midnight, when a new empty day begins.
    func getTimeline(in context: Context, completion: @escaping (Timeline<MoodEntry>) -> Void) {
        let store = MoodStore()
        let midnight = Day.calendar.startOfDay(for: Day.today.adding(days: 1).date)
        completion(Timeline(entries: [MoodEntry(date: .now, store: store),
                                      MoodEntry(date: midnight, store: store)],
                            policy: .after(midnight.addingTimeInterval(3600))))
    }
}

/// Adds or removes a mood straight from the Home Screen, for the date the widget shows.
struct ToggleMood: AppIntent {
    static let title: LocalizedStringResource = "Add or remove a mood"
    static let isDiscoverable = false

    @Parameter(title: "Mood") var mood: String
    @Parameter(title: "Day") var day: String

    init() {}
    init(_ mood: Mood, on day: Day) {
        self.mood = mood.rawValue
        self.day = day.key
    }

    func perform() async throws -> some IntentResult {
        if let mood = Mood(rawValue: mood), let day = Day(key: day) { MoodStore().toggle(mood, on: day) }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

// MARK: Today

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Today", provider: MoodProvider()) { TodayWidgetView(entry: $0) }
            .configurationDisplayName("Today")
            .description("Today's drop. The wider one lets you add moods with a tap.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: MoodEntry

    var body: some View {
        let moods = entry.store.moods(on: entry.today)
        VStack(alignment: .leading, spacing: 7) {
            if family == .systemMedium {
                Text(entry.today.date, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.system(.footnote, design: .rounded, weight: .semibold))
                    .lineLimit(1)
            }
            content(moods)
        }
        // Show changes at once. Animated, the widget can stay one tap behind.
        .withoutAnimation()
        .containerBackground(for: .widget) { MoodBackground(moods: moods) }
    }

    private func content(_ moods: [Mood]) -> some View {
        HStack(spacing: 14) {
            StillDrop(moods: moods)
                .id(moods)
                .transition(.identity)
                .overlay {
                    Text(moods.isEmpty ? "How do you do?" : moods.names)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.5)
                        .foregroundStyle(.black.opacity(0.8))
                        .padding(family == .systemMedium ? 15 : 20)
                }
                .aspectRatio(1, contentMode: .fit)
            if family == .systemMedium {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(0..<4, id: \.self) { row in
                        GridRow {
                            tile(Mood.allCases[row * 2], moods)
                            tile(Mood.allCases[row * 2 + 1], moods)
                        }
                    }
                }
                .id(moods)
                .transition(.identity)
            }
        }
    }

    private func tile(_ mood: Mood, _ chosen: [Mood]) -> some View {
        let isInside = chosen.contains(mood)
        let shape = RoundedRectangle(cornerRadius: 10)
        return Button(intent: ToggleMood(mood, on: entry.today)) {
            Text(mood.name)
                .font(.system(.caption2, design: .rounded, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(isInside ? AnyShapeStyle(.secondary) : AnyShapeStyle(.black.opacity(0.8)))
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    // Like in the app: a mood that is in the drop leaves an empty spot.
                    if isInside {
                        shape.strokeBorder(mood.color, style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
                    } else {
                        shape.fill(mood.color.opacity(0.85))
                    }
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isInside ? "\(mood.name), added" : mood.name)
    }
}

// MARK: Calendar

struct CalendarWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Calendar", provider: MoodProvider()) { CalendarWidgetView(entry: $0) }
            .configurationDisplayName("Calendar")
            .description("This month or your whole year in colour.")
            .supportedFamilies([.systemSmall, .systemLarge])
    }
}

private struct CalendarWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: MoodEntry

    var body: some View {
        let today = entry.today
        Group {
            if family == .systemLarge {
                Grid(horizontalSpacing: 14, verticalSpacing: 10) {
                    ForEach(0..<4, id: \.self) { row in
                        GridRow {
                            ForEach(1...3, id: \.self) { column in
                                MonthSquares(store: entry.store, today: today, gap: 2,
                                             month: Month(year: today.year, month: row * 3 + column))
                            }
                        }
                    }
                }
            } else {
                MonthSquares(store: entry.store, today: today, gap: 3,
                             month: Month(year: today.year, month: today.month))
            }
        }
        .id(entry.date)
        .transition(.identity)
        .withoutAnimation()
        .containerBackground(for: .widget) {
            MoodBackground(moods: entry.store.stats(in: Month(year: today.year, month: today.month))
                .prefix(3).map(\.mood))
        }
    }
}

private struct MonthSquares: View {
    let store: MoodStore
    let today: Day
    let gap: CGFloat
    let month: Month

    var body: some View {
        let weeks = month.weeks()
        VStack(alignment: .leading, spacing: gap + 2) {
            Text(month.firstDay.date, format: .dateTime.month(gap > 2 ? .wide : .abbreviated))
                .font(.system(gap > 2 ? .subheadline : .caption2, design: .rounded, weight: .semibold))
            VStack(spacing: gap) {
                ForEach(0..<6, id: \.self) { row in
                    HStack(spacing: gap) {
                        ForEach(0..<7, id: \.self) { column in
                            square(row < weeks.count ? weeks[row][column] : nil)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(month.firstDay.date, format: .dateTime.month(.wide)))
        .accessibilityValue("\(store.daysLogged(in: month)) days coloured")
    }

    private func square(_ day: Day?) -> some View {
        let shape = RoundedRectangle(cornerRadius: gap + 1)
        return shape
            .fill(day.map { store.moods(on: $0).fill } ?? AnyShapeStyle(.clear))
            .overlay { if day == today { shape.strokeBorder(.primary, lineWidth: 1) } }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct MoodBackground: View {
    @Environment(\.colorScheme) private var colorScheme
    let moods: [Mood]

    var body: some View {
        FluidMesh(colors: ColorFlow(moods).colors(at: .now), time: 1.2)
            .opacity(colorScheme == .dark ? 0.26 : 0.36)
            .background(Color(.systemBackground))
    }
}

private extension View {
    func withoutAnimation() -> some View {
        contentTransition(.identity).transaction {
            $0.animation = nil
            $0.disablesAnimations = true
        }
    }
}
