import SwiftUI

struct YearView: View {
    @Environment(MoodStore.self) private var store
    @State private var year = Day.today.year
    @State private var path: [Month] = []
    /// The month on screen, which changes when you swipe. Closing it zooms back to its square.
    @State private var shown = Month(year: Day.today.year, month: Day.today.month)
    @Namespace private var zoom

    @Environment(\.horizontalSizeClass) private var widthClass

    /// Three months side by side, or four on a wide screen such as an open iPhone Duo.
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top),
              count: widthClass == .regular ? 4 : 3)
    }

    var body: some View {
        let coloured = store.daysLogged(inYear: year)
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 20) {
                    PeriodStepper(
                        title: String(year),
                        subtitle: coloured == 1 ? "1 day coloured" : "\(coloured) days coloured",
                        canGoForward: year < store.today.year) { year += $0 }

                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(1...12, id: \.self) { number in
                            let month = Month(year: year, month: number)
                            Button {
                                shown = month
                                path = [month]
                            } label: { MiniMonth(month: month) }
                                .buttonStyle(.plain)
                                .matchedTransitionSource(id: month, in: zoom)
                        }
                    }

                    MoodLegend().glassCard()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: 820)
                .frame(maxWidth: .infinity)
            }
            .background { FluidBackground(moods: store.stats(inYear: year).prefix(3).map(\.mood)) }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Month.self) { month in
                MonthPager(month: $shown, opened: month, store: store)
                    .navigationTransition(.zoom(sourceID: path.isEmpty ? month : shown, in: zoom))
            }
            .onChange(of: shown) { year = shown.year }
        }
    }
}

/// One small month of coloured squares.
private struct MiniMonth: View {
    @Environment(MoodStore.self) private var store
    let month: Month

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(month.firstDay.date, format: .dateTime.month(.abbreviated))
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
            VStack(spacing: 2) {
                let weeks = month.weeks()
                // Always six rows, so every card has the same height.
                ForEach(0..<6, id: \.self) { row in
                    HStack(spacing: 2) {
                        ForEach(0..<7, id: \.self) { column in
                            square(row < weeks.count ? weeks[row][column] : nil)
                        }
                    }
                }
            }
        }
        .glassCard(cornerRadius: 20, padding: 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(month.firstDay.date, format: .dateTime.month(.wide)))
        .accessibilityValue("\(store.daysLogged(in: month)) days coloured")
        .accessibilityAddTraits(.isButton)
    }

    private func square(_ day: Day?) -> some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(day.map { store.moods(on: $0).fill } ?? AnyShapeStyle(.clear))
            .aspectRatio(1, contentMode: .fit)
    }
}
