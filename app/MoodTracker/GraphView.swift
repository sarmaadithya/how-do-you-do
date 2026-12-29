import SwiftUI
import Charts

/// What one point in the graph stands for.
enum GraphStep: String, CaseIterable, Identifiable {
    case day = "Days", week = "Weeks", month = "Months", year = "Years"
    var id: String { rawValue }

    private var unit: Calendar.Component {
        switch self {
        case .day: .day
        case .week: .weekOfYear
        case .month: .month
        case .year: .year
        }
    }

    /// Noon on the first day of the period that holds the given day.
    func start(of day: Day) -> Date {
        guard self != .day, let period = Day.calendar.dateInterval(of: unit, for: day.date) else { return day.date }
        return Day(period.start).date
    }

    func next(after start: Date) -> Date {
        Day.calendar.date(byAdding: unit, value: 1, to: start) ?? start
    }

    func title(_ start: Date) -> String {
        switch self {
        case .day: start.formatted(.dateTime.weekday(.wide).day().month(.wide).year())
        case .week: "Week of \(start.formatted(.dateTime.day().month(.wide).year()))"
        case .month: start.formatted(.dateTime.month(.wide).year())
        case .year: start.formatted(.dateTime.year())
        }
    }

    /// A step that keeps the line readable for this many days.
    static func suiting(days: Int) -> GraphStep {
        days <= 62 ? .day : days <= 550 ? .week : .month
    }
}

struct GraphPoint: Identifiable, Equatable {
    let start: Date
    let score: Double
    let daysLogged: Int
    /// Goes up after every gap, so the line stops where nothing was logged.
    let stretch: Int
    var id: Date { start }
}

extension MoodStore {
    /// The average score of each period. A day with several moods is the average of those moods,
    /// every logged day counts the same, and days without moods are skipped.
    func graph(in days: ClosedRange<Day>, by step: GraphStep) -> [GraphPoint] {
        let keys = days.lowerBound.key...days.upperBound.key
        var sums: [Date: (total: Double, days: Int)] = [:]
        for (key, moods) in entries where keys.contains(key) && !moods.isEmpty {
            guard let day = Day(key: key) else { continue }
            let score = moods.map(\.score).reduce(0, +) / Double(moods.count)
            sums[step.start(of: day), default: (0, 0)].total += score
            sums[step.start(of: day), default: (0, 0)].days += 1
        }
        var points: [GraphPoint] = []
        for (start, sum) in sums.sorted(by: { $0.key < $1.key }) {
            var stretch = 0
            if let last = points.last {
                let isNext = Day(step.next(after: last.start)) == Day(start)
                stretch = last.stretch + (isNext ? 0 : 1)
            }
            points.append(GraphPoint(start: start, score: sum.total / Double(sum.days),
                                     daysLogged: sum.days, stretch: stretch))
        }
        return points
    }
}

/// Your average mood over time, as a line from 3 (excited) down to -3 (unhappy).
struct GraphView: View {
    @Environment(MoodStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var from: Day
    @State private var to: Day
    @State private var chosenStep: GraphStep?
    @State private var isPickingDates = false
    @State private var touched: Date?

    init(store: MoodStore) {
        _from = State(initialValue: min(store.firstLoggedDay ?? store.today, Self.monthBefore(store.today)))
        _to = State(initialValue: store.today)
    }

    private var length: Int {
        Day.calendar.dateComponents([.day], from: from.date, to: to.date).day ?? 0
    }
    private var step: GraphStep { chosenStep ?? .suiting(days: length) }

    var body: some View {
        let points = store.graph(in: from...to, by: step)
        let selected = touched.flatMap { nearest(to: $0, in: points) }
        VStack(spacing: 16) {
            HStack {
                Color.clear.frame(width: 44, height: 44)
                Spacer()
                Text("Your mood over time")
                    .font(.system(.headline, design: .rounded))
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.headline).frame(width: 32, height: 32)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel("Close")
            }
            Picker("One point for each of the", selection: Binding { step } set: { choose($0) }) {
                ForEach(GraphStep.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            if points.isEmpty {
                ContentUnavailableView("No moods logged between these dates", systemImage: "chart.xyaxis.line")
            } else {
                summary(points, selected)
                MoodLine(points: points, step: step, range: from.date...to.date,
                         selected: selected, touched: $touched)
                    .glassCard()
                if step == .day, points.count > Self.crowd {
                    Text("Each dot is a day. The line is the 30-day average.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            dates
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { FluidBackground(moods: store.stats(in: from...to).prefix(3).map(\.mood)) }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 40).onEnded { drag in
            // Swipe down to close.
            if drag.translation.height > max(80, abs(drag.translation.width)) { dismiss() }
        })
        .sensoryFeedback(.selection, trigger: selected?.start)
        .sheet(isPresented: $isPickingDates) { RangePicker(from: $from, to: $to) }
        .onChange(of: from) { touched = nil }
        .onChange(of: to) { touched = nil }
    }

    /// The average of everything shown, or of the point under your finger.
    private func summary(_ points: [GraphPoint], _ selected: GraphPoint?) -> some View {
        let days = points.map(\.daysLogged).reduce(0, +)
        let average = points.map { $0.score * Double($0.daysLogged) }.reduce(0, +) / Double(max(days, 1))
        let shown = selected?.daysLogged ?? days
        return VStack(spacing: 2) {
            Text(GraphView.text(selected?.score ?? average))
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .monospacedDigit()
            Text(selected.map { step.title($0.start) } ?? "Average")
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
            Text(detail(selected, days: shown))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }

    private func detail(_ selected: GraphPoint?, days: Int) -> String {
        if step == .day, let selected { return store.moods(on: Day(selected.start)).names }
        return days == 1 ? "1 day logged" : "\(days) days logged"
    }

    private var dates: some View {
        Menu {
            Button("Last month") { show(from: Self.monthBefore(store.today)) }
            Button("This year") { show(from: min(Day(year: store.today.year, month: 1, day: 1),
                                                 Self.monthBefore(store.today))) }
            Button("Last 12 months") {
                let date = Day.calendar.date(byAdding: .year, value: -1, to: store.today.date)
                show(from: Day(date ?? store.today.date).adding(days: 1))
            }
            Button("Everything") { show(from: min(store.firstLoggedDay ?? store.today,
                                                  Self.monthBefore(store.today))) }
            Divider()
            Button("Choose dates", systemImage: "calendar") { isPickingDates = true }
        } label: {
            Label((from.date..<max(to.date, from.date)).formatted(.interval.day().month(.abbreviated).year()),
                  systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .padding(.vertical, 5)
        }
        .buttonStyle(.glass)
        .accessibilityHint("Changes the dates")
    }

    private func show(from day: Day) {
        withAnimation(.smooth) {
            from = day
            to = store.today
            chosenStep = nil
        }
    }

    private func choose(_ step: GraphStep) {
        touched = nil
        withAnimation(.smooth) { chosenStep = step }
    }

    private func nearest(to date: Date, in points: [GraphPoint]) -> GraphPoint? {
        points.min { abs($0.start.timeIntervalSince(date)) < abs($1.start.timeIntervalSince(date)) }
    }

    private static func monthBefore(_ day: Day) -> Day { ColoursView.latestStart(before: day) }

    static let crowd = 200

    /// The average of the 30 days around each day. A gap of more than 30 days ends the line.
    static func smoothed(_ points: [GraphPoint]) -> [GraphPoint] {
        let half = 15.0 * 86_400
        var result: [GraphPoint] = []
        var low = 0, high = 0, total = 0.0
        for point in points {
            while high < points.count, points[high].start.timeIntervalSince(point.start) <= half {
                total += points[high].score
                high += 1
            }
            while point.start.timeIntervalSince(points[low].start) > half {
                total -= points[low].score
                low += 1
            }
            let isGap = result.last.map { point.start.timeIntervalSince($0.start) > 2 * half } ?? false
            result.append(GraphPoint(start: point.start, score: total / Double(high - low), daysLogged: 1,
                                     stretch: (result.last?.stretch ?? 0) + (isGap ? 1 : 0)))
        }
        return result
    }

    /// "+1.4", "0.0" or "−0.6"
    static func text(_ score: Double) -> String {
        let rounded = (score * 10).rounded() / 10
        return (rounded == 0 ? 0 : rounded)
            .formatted(.number.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false)))
    }
}

private struct MoodLine: View {
    let points: [GraphPoint]
    let step: GraphStep
    let range: ClosedRange<Date>
    let selected: GraphPoint?
    @Binding var touched: Date?

    private static let top = 3.3
    /// The line takes the colour of the mood it is level with.
    private static let colours = LinearGradient(
        stops: [Mood.sad, .anxious, .tired, .meh, .calm, .happy, .excited].map {
            .init(color: $0.color, location: ($0.score + top) / (2 * top))
        }, startPoint: .bottom, endPoint: .top)

    var body: some View {
        let first = min(points.first?.start ?? range.lowerBound, range.lowerBound)
        let last = max(points.last?.start ?? range.upperBound, range.upperBound)
        let sizes = Dictionary(grouping: points, by: \.stretch).mapValues(\.count)
        let showsDots = points.count <= 45
        // Hundreds of single days would fill the graph, so those become dots with a line through them.
        let isCrowded = step == .day && points.count > GraphView.crowd
        let line = isCrowded ? GraphView.smoothed(points) : points
        Chart {
            RuleMark(y: .value("Score", 0))
                .foregroundStyle(.secondary.opacity(0.5))
                .lineStyle(StrokeStyle(lineWidth: 1))
            if isCrowded {
                ForEach(points) { point in
                    PointMark(x: .value("Date", point.start), y: .value("Score", point.score))
                        .foregroundStyle(Self.colours.opacity(0.3))
                        .symbolSize(7)
                        .alignsMarkStylesWithPlotArea()
                }
            }
            // A faint line bridges the gaps.
            ForEach(line) { point in
                LineMark(x: .value("Date", point.start), y: .value("Score", point.score),
                         series: .value("Line", "gaps"))
                    .foregroundStyle(.secondary.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 4]))
            }
            ForEach(line) { point in
                LineMark(x: .value("Date", point.start), y: .value("Score", point.score),
                         series: .value("Line", "\(point.stretch)"))
                    .foregroundStyle(Self.colours)
                    .lineStyle(StrokeStyle(lineWidth: points.count > 200 && !isCrowded ? 1.8 : 3, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
                    .alignsMarkStylesWithPlotArea()
            }
            ForEach(isCrowded ? [] : points.filter { showsDots || sizes[$0.stretch] == 1 }) { point in
                PointMark(x: .value("Date", point.start), y: .value("Score", point.score))
                    .foregroundStyle(Self.colours)
                    .symbolSize(showsDots ? 46 : 14)
                    .alignsMarkStylesWithPlotArea()
            }
            if let selected {
                RuleMark(x: .value("Date", selected.start))
                    .foregroundStyle(.secondary.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                PointMark(x: .value("Date", selected.start), y: .value("Score", selected.score))
                    .foregroundStyle(.primary)
                    .symbolSize(90)
            }
        }
        .chartXScale(domain: first...last, range: .plotDimension(padding: 8))
        .chartYScale(domain: -Self.top...Self.top)
        .chartLegend(.hidden)
        .chartXSelection(value: $touched)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine().foregroundStyle(.secondary.opacity(0.3))
                AxisValueLabel().foregroundStyle(Color.primary.opacity(0.7))
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: [-3, -2, -1, 0, 1, 2, 3]) { value in
                AxisGridLine().foregroundStyle(.secondary.opacity(0.3))
                AxisValueLabel(horizontalSpacing: 8) {
                    if let score = value.as(Int.self) { label(score) }
                }
            }
        }
        .accessibilityLabel("Your mood over time")
    }

    private func label(_ score: Int) -> some View {
        let names = Mood.allCases.filter { Int($0.score) == score }.map(\.name).joined(separator: "\n")
        return HStack(spacing: 5) {
            Text(names).foregroundStyle(Color.primary.opacity(0.7))
            Text("\(score)").fontWeight(.bold).foregroundStyle(Color.primary).monospacedDigit()
        }
        .font(.system(size: 10, design: .rounded))
        .multilineTextAlignment(.trailing)
    }
}
