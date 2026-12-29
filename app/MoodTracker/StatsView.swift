import SwiftUI
import Charts

struct StatsView: View {
    private enum Scope: String, CaseIterable, Identifiable {
        case month = "Month"
        case year = "Year"
        var id: String { rawValue }
    }

    @Environment(MoodStore.self) private var store
    @State private var scope = Scope.month
    @State private var month = Month(year: Day.today.year, month: Day.today.month)
    @State private var year = Day.today.year
    @State private var highlighted: Mood?
    @State private var isExporting = false
    @State private var showsColours = false
    @State private var showsGraph = false
    @AppStorage(ExportReminder.tappedKey) private var opensExport = false
    @AppStorage("introVersion") private var introVersion = 0

    private var currentMonth: Month { Month(year: store.today.year, month: store.today.month) }

    private var title: String {
        scope == .month
            ? month.firstDay.date.formatted(.dateTime.month(.wide).year())
            : String(year)
    }

    private var canGoForward: Bool {
        scope == .month ? month < currentMonth : year < store.today.year
    }

    var body: some View {
        let stats = scope == .month ? store.stats(in: month) : store.stats(inYear: year)
        let logged = scope == .month ? store.daysLogged(in: month) : store.daysLogged(inYear: year)
        ScrollView {
            VStack(spacing: 20) {
                PeriodStepper(title: title,
                              subtitle: logged == 1 ? "1 day logged" : "\(logged) days logged",
                              canGoForward: canGoForward) { amount in
                    if scope == .month {
                        month = month.adding(months: amount)
                    } else {
                        year += amount
                    }
                }

                HStack(spacing: 10) {
                    Picker("Period", selection: $scope.animation(.smooth)) {
                        ForEach(Scope.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    iconButton("chart.xyaxis.line", "See your graph") { showsGraph = true }
                    iconButton("swatchpalette", "See your colours") { showsColours = true }
                    iconButton("square.and.arrow.up", "Export and import") { isExporting = true }
                }

                if stats.isEmpty {
                    ContentUnavailableView(
                        "No moods yet",
                        systemImage: "chart.pie",
                        description: Text("Days you log in \(title) will show up here."))
                        .padding(.top, 40)
                } else {
                    MoodPie(stats: stats, highlighted: $highlighted)
                        .frame(height: 270)
                        .padding(.vertical, 4)
                    MoodBreakdown(stats: stats, highlighted: $highlighted)
                        .glassCard()
                    Text("Every day counts the same. A day with several moods is split evenly between them.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                Button("How it works") { withAnimation(.smooth) { introVersion = 0 } }
                    .font(.footnote)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .background { FluidBackground(moods: stats.prefix(3).map(\.mood)) }
        .sensoryFeedback(.selection, trigger: highlighted)
        .onChange(of: opensExport, initial: true) {
            guard opensExport else { return }
            opensExport = false
            showsColours = false
            showsGraph = false
            isExporting = true
        }
        .sheet(isPresented: $isExporting) {
            ExportView(scope: scope == .month ? .month : .year,
                       month: scope == .month ? month : Month(year: year, month: currentMonth.month))
        }
        .fullScreenCover(isPresented: $showsColours) { ColoursView(store: store) }
        .fullScreenCover(isPresented: $showsGraph) { GraphView(store: store) }
        .onChange(of: title) { highlighted = nil }
    }
}

extension StatsView {
    private func iconButton(_ icon: String, _ label: String,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .frame(width: 22, height: 24)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .accessibilityLabel(label)
    }
}

private struct MoodPie: View {
    let stats: [MoodStat]
    @Binding var highlighted: Mood?
    @State private var touched: Double?

    var body: some View {
        Chart(stats) { item in
            let isDimmed = highlighted != nil && highlighted != item.mood
            SectorMark(angle: .value("Share", item.share),
                       outerRadius: .ratio(isDimmed ? 0.88 : 1),
                       angularInset: 1.5)
                .cornerRadius(7)
                .foregroundStyle(item.mood.color.gradient)
                .opacity(isDimmed ? 0.45 : 1)
                .annotation(position: .overlay) {
                    // Smaller slices are listed below, where the text fits.
                    if item.share >= 0.07 {
                        Text(item.share, format: .percent.precision(.fractionLength(0)))
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(.black.opacity(0.78))
                    }
                }
        }
        .chartLegend(.hidden)
        .chartAngleSelection(value: $touched)
        .onChange(of: touched) { _, value in
            guard let value else { return }
            var end = 0.0
            let hit = stats.first { end += $0.share; return value <= end }?.mood
            withAnimation(.spring(duration: 0.35, bounce: 0.3)) { highlighted = hit }
        }
        .animation(.smooth(duration: 0.5), value: stats)
        .shadow(color: .black.opacity(0.12), radius: 18, y: 10)
        .accessibilityHidden(true) // The list below says the same thing.
    }
}

private struct MoodBreakdown: View {
    let stats: [MoodStat]
    @Binding var highlighted: Mood?

    var body: some View {
        VStack(spacing: 4) {
            ForEach(stats) { item in
                Button {
                    withAnimation(.spring(duration: 0.35, bounce: 0.3)) {
                        highlighted = highlighted == item.mood ? nil : item.mood
                    }
                } label: {
                    HStack(spacing: 12) {
                        Circle().fill(item.mood.color.gradient).frame(width: 22, height: 22)
                        Text(item.mood.name)
                            .font(.system(.body, design: .rounded, weight: .medium))
                        Spacer()
                        Text(item.daysFelt == 1 ? "felt on 1 day" : "felt on \(item.daysFelt) days")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(item.share, format: .percent.precision(.fractionLength(0)))
                            .font(.system(.body, design: .rounded, weight: .bold))
                            .frame(minWidth: 48, alignment: .trailing)
                    }
                    .monospacedDigit()
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                    .opacity(highlighted == nil || highlighted == item.mood ? 1 : 0.4)
                }
                .buttonStyle(.plain)
            }
        }
        .animation(.smooth, value: stats)
    }
}
