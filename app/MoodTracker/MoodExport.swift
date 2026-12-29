import Foundation

/// Turns the days in a period into an Excel workbook with three sheets.
struct MoodExport {
    let store: MoodStore
    let days: ClosedRange<Day>

    private var included: [Day] { store.daysWithContent.filter(days.contains) }

    func workbook() -> ExcelFile {
        let moods = Mood.allCases
        let dayRows: [[ExcelFile.Cell]] = included.map { day in
            let chosen = store.moods(on: day)
            return [.date(day), .text(day.date.formatted(.dateTime.weekday(.wide))),
                    .text(chosen.map(\.name).joined(separator: ", "))]
                // A day with only a note has no mood data, so its cells stay empty.
                + moods.map { chosen.isEmpty ? .empty : .number(chosen.contains($0) ? 1 : 0) }
                + [.wrapped(store.note(on: day))]
        }
        let logged = included.filter { !store.moods(on: $0).isEmpty }
        let months = Set(logged.map { Month(year: $0.year, month: $0.month) }).sorted()
        let years = Set(logged.map(\.year)).sorted()

        return ExcelFile(sheets: [
            .init(name: "Days", widths: [13, 13, 30] + moods.map { _ in 11 } + [50],
                  rows: [[.header("Date"), .header("Weekday"), .header("Moods")]
                         + moods.map { .moodHeader($0.name, $0) } + [.header("Note")]] + dayRows),
            summary("Months", first: "Month", periods: months.map {
                (.month($0), $0.firstDay...$0.lastDay)
            }),
            summary("Years", first: "Year", periods: years.map {
                (.number(Double($0)), MoodStore.days(ofYear: $0))
            }),
        ])
    }

    /// One row per month or year, counting only the days that were exported.
    private func summary(_ name: String, first: String,
                         periods: [(ExcelFile.Cell, ClosedRange<Day>)]) -> ExcelFile.Sheet {
        let moods = Mood.allCases
        let header: [ExcelFile.Cell] = [.header(first), .header("Days logged")]
            + moods.map { .moodHeader("\($0.name) days", $0) }
            + moods.map { .moodHeader("\($0.name) %", $0) }
        let rows: [[ExcelFile.Cell]] = periods.map { label, period in
            let part = period.clamped(to: days)
            let stats = Dictionary(uniqueKeysWithValues: store.stats(in: part).map { ($0.mood, $0) })
            return [label, .number(Double(store.daysLogged(in: part)))]
                + moods.map { .number(Double(stats[$0]?.daysFelt ?? 0)) }
                + moods.map { .percent(stats[$0]?.share ?? 0) }
        }
        return .init(name: name, widths: [18, 12] + moods.map { _ in 15 } + moods.map { _ in 13 },
                     rows: [header] + rows)
    }

    /// Writes the workbook to a temporary file, ready to share.
    func write(named name: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Export")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("How do you do \(name).xlsx")
        try workbook().data().write(to: url, options: .atomic)
        return url
    }
}
