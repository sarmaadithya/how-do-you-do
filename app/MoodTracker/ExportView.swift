import SwiftUI
import UniformTypeIdentifiers

/// Pick a period, then share it as an Excel file.
struct ExportView: View {
    enum Scope: String, CaseIterable, Identifiable {
        case day = "Day", month = "Month", year = "Year", dates = "Dates", all = "All"
        var id: String { rawValue }
    }

    @Environment(MoodStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var scope: Scope
    @State var month: Month
    @State private var day = Date()
    @State private var from = Month(year: Day.today.year, month: Day.today.month).firstDay.date
    @State private var to = Date()
    @State private var file: URL?
    @State private var isChoosingFile = false
    @State private var found: MoodImport?
    @State private var problem: String?

    var body: some View {
        let logged = store.daysWithContent.filter(days.contains).count
        NavigationStack {
            VStack(spacing: 18) {
                Picker("Period", selection: $scope.animation(.smooth)) {
                    ForEach(Scope.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                choices
                    .frame(maxWidth: .infinity, minHeight: 104)
                    .glassCard(cornerRadius: 24, padding: 14)

                Text(logged == 1 ? "1 day to export" : "\(logged) days to export")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())

                if let file, logged > 0 {
                    ShareLink(item: file) { exportLabel }
                        .buttonStyle(.glassProminent)
                } else {
                    Button {} label: { exportLabel }
                        .buttonStyle(.glassProminent)
                        .disabled(true)
                }
                ReminderToggle()
                Button("Import from an Excel file") { isChoosingFile = true }
                    .font(.system(.subheadline, design: .rounded, weight: .medium))
                    .frame(minHeight: 36)
                Spacer(minLength: 0)
            }
            .padding(20)
            .navigationTitle("Export and import")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.height(530)])
        .fileImporter(isPresented: $isChoosingFile,
                      allowedContentTypes: [UTType("org.openxmlformats.spreadsheetml.sheet") ?? .data]) { result in
            read(result)
        }
        .sheet(item: $found) { file in
            ImportView(file: file) { dismiss() }
        }
        .alert("Import didn't work", isPresented: .init { problem != nil } set: { if !$0 { problem = nil } }) {
            Button("OK") {}
        } message: {
            Text(problem ?? "")
        }
        .task(id: days) { file = try? MoodExport(store: store, days: days).write(named: fileName) }
        // Keep the range the right way round.
        .onChange(of: from) { if from > to { to = from } }
        .onChange(of: to) { if to < from { from = to } }
    }

    private func read(_ result: Result<URL, any Error>) {
        do {
            let url = try result.get()
            // Files from iCloud Drive and other apps need permission to be opened.
            let isGranted = url.startAccessingSecurityScopedResource()
            defer { if isGranted { url.stopAccessingSecurityScopedResource() } }
            found = try MoodImport(data: Data(contentsOf: url), today: store.today)
        } catch {
            problem = (error as? MoodImport.Problem ?? .unreadable).errorDescription
        }
    }

    private var exportLabel: some View {
        Label("Export", systemImage: "square.and.arrow.up")
            .font(.system(.headline, design: .rounded))
            .frame(maxWidth: 240, minHeight: 34)
    }

    @ViewBuilder private var choices: some View {
        switch scope {
        case .day:
            DatePicker("Day", selection: $day, in: ...Date(), displayedComponents: .date)
        case .month:
            HStack(spacing: 0) {
                Picker("Month", selection: monthNumber) {
                    ForEach(1...12, id: \.self) { number in
                        Text(Month(year: 2026, month: number).firstDay.date, format: .dateTime.month(.wide))
                            .tag(number)
                    }
                }
                yearPicker
            }
            .pickerStyle(.wheel)
            .frame(height: 104)
            .clipped()
        case .year:
            yearPicker
                .pickerStyle(.wheel)
                .frame(height: 104)
                .clipped()
        case .dates:
            VStack(spacing: 12) {
                DatePicker("From", selection: $from, in: ...Date(), displayedComponents: .date)
                DatePicker("To", selection: $to, in: ...Date(), displayedComponents: .date)
            }
        case .all:
            Text("Everything you've logged so far")
                .font(.system(.body, design: .rounded))
        }
    }

    private var yearPicker: some View {
        Picker("Year", selection: yearNumber) {
            ForEach(firstYear...store.today.year, id: \.self) { Text(String($0)).tag($0) }
        }
    }

    private var monthNumber: Binding<Int> {
        Binding { month.month } set: { month = Month(year: month.year, month: $0) }
    }

    private var yearNumber: Binding<Int> {
        Binding { month.year } set: { month = Month(year: $0, month: month.month) }
    }

    private var firstYear: Int {
        min(store.daysWithContent.first?.year ?? store.today.year, month.year, store.today.year)
    }

    private var days: ClosedRange<Day> {
        switch scope {
        case .day: return Day(day)...Day(day)
        case .month: return month.firstDay...month.lastDay
        case .year: return MoodStore.days(ofYear: month.year)
        case .dates: return min(Day(from), Day(to))...max(Day(from), Day(to))
        case .all:
            let first = store.daysWithContent.first ?? store.today
            return min(first, store.today)...store.today
        }
    }

    private var fileName: String {
        switch scope {
        case .day: return days.lowerBound.key
        case .month: return month.id
        case .year: return String(month.year)
        case .dates: return "\(days.lowerBound.key) to \(days.upperBound.key)"
        case .all: return "all days"
        }
    }
}

extension MoodImport: Identifiable {
    var id: Int { days.count }
}

/// Shows what is in the file before anything changes.
private struct ImportView: View {
    @Environment(MoodStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let file: MoodImport
    let finish: () -> Void
    @State private var usesFile = false
    @State private var isDone = false

    var body: some View {
        let additions = file.additions(to: store)
        let conflicts = file.conflicts(with: store)
        NavigationStack {
            VStack(spacing: 18) {
                if isDone {
                    Spacer(minLength: 0)
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 52))
                        .foregroundStyle(.tint)
                    Text("Your moods are back")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                    Spacer(minLength: 0)
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(period).font(.system(.headline, design: .rounded))
                        line("In this file", count(file.days.count, "day"))
                        line("With a note", count(file.noteCount, "day"))
                        line("New on this iPhone", count(additions, "day"))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassCard(cornerRadius: 24)

                    if conflicts > 0 {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("\(count(conflicts, "day")) \(conflicts == 1 ? "is" : "are") different on this iPhone. Which should stay?")
                                .font(.subheadline)
                                .fixedSize(horizontal: false, vertical: true)
                            Picker("Keep", selection: $usesFile) {
                                Text("This iPhone").tag(false)
                                Text("The file").tag(true)
                            }
                            .pickerStyle(.segmented)
                        }
                        .glassCard(cornerRadius: 24)
                    }

                    let hasWork = additions > 0 || (conflicts > 0 && usesFile)
                    Button {
                        store.add(file, replacing: usesFile)
                        if store.saveFailed { return }
                        withAnimation(.smooth) { isDone = true }
                    } label: {
                        Text(hasWork ? "Import" : "Nothing new to import")
                            .font(.system(.headline, design: .rounded))
                            .frame(maxWidth: 240, minHeight: 34)
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(!hasWork)
                    if store.saveFailed {
                        Text("Couldn't save. Check that your iPhone has free storage.")
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(20)
            .navigationTitle("Import")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { if isDone { finish() } else { dismiss() } }
                }
            }
        }
        .presentationDetents([.height(460)])
        .sensoryFeedback(.success, trigger: isDone)
    }

    private var period: String {
        let days = file.days.keys.sorted()
        guard let first = days.first, let last = days.last else { return "" }
        let style = Date.FormatStyle.dateTime.day().month(.abbreviated).year()
        return first == last ? first.date.formatted(style)
            : "\(first.date.formatted(style)) to \(last.date.formatted(style))"
    }

    private func count(_ number: Int, _ word: String) -> String {
        "\(number) \(word)\(number == 1 ? "" : "s")"
    }

    private func line(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value).fontWeight(.semibold).monospacedDigit()
        }
        .font(.system(.body, design: .rounded))
    }
}
