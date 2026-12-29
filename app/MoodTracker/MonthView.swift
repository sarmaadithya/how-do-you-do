import SwiftUI

/// Full-size months side by side. Swipe to go from one to the next.
struct MonthPager: View {
    @Environment(MoodStore.self) private var store
    @Binding var month: Month
    @State private var shown: Month?
    private let months: [Month]

    /// `opened` is the month that was tapped. The list must not change while swiping, so it
    /// depends on that and not on the month on screen.
    init(month: Binding<Month>, opened: Month, store: MoodStore) {
        _month = month
        _shown = State(initialValue: opened)
        // From the year before the first entry up to the end of this year.
        let first = Month(year: min(store.firstLoggedDay?.year ?? opened.year, opened.year) - 1, month: 1)
        let last = max(store.today.year, opened.year)
        months = (0..<(last - first.year + 1) * 12).map { first.adding(months: $0) }
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(months) { month in
                        MonthView(month: month)
                            // Each page fills the whole screen, so the next month never peeks out
                            // beside the buttons, and keeps its content clear of the bars.
                            .safeAreaPadding(proxy.safeAreaInsets)
                            .containerRelativeFrame(.horizontal)
                            .id(month)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $shown)
            .scrollIndicators(.hidden)
            .scrollEdgeEffectHidden(true, for: .all)
            .ignoresSafeArea(.container)
        }
        .background { FluidBackground(moods: store.stats(in: month).prefix(3).map(\.mood)) }
        .navigationTitle(Text(month.firstDay.date, format: .dateTime.month(.wide).year()))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .onChange(of: shown) { if let shown { month = shown } }
        .sensoryFeedback(.selection, trigger: month)
    }
}

/// One month. Tap a day to add or change its moods.
private struct MonthView: View {
    @Environment(MoodStore.self) private var store
    let month: Month
    @State private var editing: Day?

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                            Text(symbol)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .accessibilityHidden(true)

                    ForEach(Array(month.weeks().enumerated()), id: \.offset) { _, week in
                        HStack(spacing: 6) {
                            ForEach(0..<7, id: \.self) { index in
                                if let day = week[index] {
                                    dayButton(day)
                                } else {
                                    Color.clear.aspectRatio(1, contentMode: .fit)
                                }
                            }
                        }
                    }
                }
                .glassCard(padding: 14)
                MoodLegend().glassCard()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollEdgeEffectHidden(true, for: .all)
        .sheet(item: $editing) { DayEditor(day: $0) }
    }

    private func dayButton(_ day: Day) -> some View {
        let moods = store.moods(on: day)
        let isToday = day == store.today
        let hasNote = !store.note(on: day).isEmpty
        return Button { editing = day } label: {
            RoundedRectangle(cornerRadius: 13)
                .fill(moods.fill)
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    Text(String(day.day))
                        .font(.system(.callout, design: .rounded, weight: isToday ? .bold : .medium))
                        .foregroundStyle(moods.isEmpty ? Color.primary : Color.black.opacity(0.8))
                }
                .overlay(alignment: .bottom) {
                    // A small dot marks a day with a note.
                    if hasNote {
                        Circle()
                            .fill(moods.isEmpty ? Color.primary : Color.black.opacity(0.7))
                            .frame(width: 4, height: 4)
                            .padding(.bottom, 5)
                    }
                }
                .overlay {
                    if isToday {
                        RoundedRectangle(cornerRadius: 13).strokeBorder(Color.primary, lineWidth: 2)
                    }
                }
                .opacity(day > store.today ? 0.35 : 1)
        }
        .buttonStyle(.plain)
        .disabled(day > store.today)
        .animation(.smooth, value: moods)
        .accessibilityLabel(Text(day.date, format: .dateTime.day().month(.wide)))
        .accessibilityValue((moods.isEmpty ? "No moods" : moods.names) + (hasNote ? ", has a note" : ""))
    }

    private var weekdaySymbols: [String] {
        let symbols = Day.calendar.shortStandaloneWeekdaySymbols
        let start = Day.calendar.firstWeekday - 1
        return Array(symbols[start...] + symbols[..<start])
    }
}

private struct DayEditor: View {
    @Environment(\.dismiss) private var dismiss
    let day: Day
    @State private var isHolding = false

    var body: some View {
        NavigationStack {
            MoodRing(day: day, prompt: "How did you feel?") { isHolding = $0 }
                .padding(.horizontal, 16)
                .frame(maxWidth: 480, maxHeight: .infinity)
            .navigationTitle(Text(day.date, format: .dateTime.weekday(.wide).day().month(.wide)))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { NoteButton(day: day) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.height(540)])
        .presentationDragIndicator(.visible)
        // Swiping down closes the panel, but not while a mood is being dragged.
        .interactiveDismissDisabled(isHolding)
    }
}
