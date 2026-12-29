import Foundation

/// The days found in an Excel file that this app exported.
struct MoodImport {
    enum Problem: LocalizedError {
        case unreadable, notOurs, empty

        var errorDescription: String? {
            switch self {
            case .unreadable: "This file can't be read. Choose an Excel file (.xlsx) that you exported from this app."
            case .notOurs: "This Excel file has no mood days in it. Choose one that you exported from this app."
            case .empty: "This file has no days to import."
            }
        }
    }

    struct Entry: Equatable {
        var moods: [Mood]
        var note: String
    }

    let days: [Day: Entry]

    init(data: Data, today: Day) throws {
        let sheet: ExcelReader
        do {
            sheet = try ExcelReader(data: data, sheet: "Days")
        } catch ExcelReader.Problem.noSheet {
            throw Problem.notOurs
        } catch {
            throw Problem.unreadable
        }
        // Columns are found by their heading, so moving or adding columns does no harm.
        var columns: [String: Int] = [:]
        for (column, title) in sheet.rows.first ?? [:] {
            columns[title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()] = column
        }
        let moodColumns = Mood.allCases.compactMap { mood in
            columns[mood.name.lowercased()].map { (mood, $0) }
        }
        guard let dateColumn = columns["date"], !moodColumns.isEmpty else { throw Problem.notOurs }

        var days: [Day: Entry] = [:]
        for row in sheet.rows.dropFirst() {
            guard let day = row[dateColumn].flatMap({ Self.day($0, from1904: sheet.countsFrom1904) }),
                  day <= today else { continue }
            let moods = moodColumns.filter { Self.isYes(row[$0.1]) }.map(\.0)
            let note = columns["note"].flatMap { row[$0] } ?? ""
            let hasNote = !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            guard !moods.isEmpty || hasNote else { continue }
            days[day] = Entry(moods: moods, note: hasNote ? note : "")
        }
        guard !days.isEmpty else { throw Problem.empty }
        self.days = days
    }

    var noteCount: Int { days.values.filter { !$0.note.isEmpty }.count }

    /// Days where the file and the phone say something different.
    func conflicts(with store: MoodStore) -> Int {
        days.filter { day, entry in
            let moods = store.moods(on: day), note = store.note(on: day)
            return !moods.isEmpty && !entry.moods.isEmpty && moods != entry.moods
                || !note.isEmpty && !entry.note.isEmpty && note != entry.note
        }.count
    }

    /// Days that would add something new to the phone.
    func additions(to store: MoodStore) -> Int {
        days.filter { day, entry in
            store.moods(on: day).isEmpty && !entry.moods.isEmpty
                || store.note(on: day).isEmpty && !entry.note.isEmpty
        }.count
    }

    private static func isYes(_ text: String?) -> Bool {
        guard let text = text?.trimmingCharacters(in: .whitespaces) else { return false }
        return Double(text).map { $0 > 0 } ?? ["true", "yes", "x"].contains(text.lowercased())
    }

    /// Excel stores a date as a number of days. A date typed as 2026-12-26 works too.
    private static func day(_ text: String, from1904: Bool) -> Day? {
        if let serial = Double(text), serial > 0, serial < 200_000 {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(secondsFromGMT: 0)!
            let days = serial.rounded(.down) + (from1904 ? 1462 : 0) - 25_569
            let parts = calendar.dateComponents([.year, .month, .day],
                                                from: Date(timeIntervalSince1970: days * 86_400))
            return Day(year: parts.year!, month: parts.month!, day: parts.day!)
        }
        guard let day = Day(key: String(text.prefix(10))), (1900...9999).contains(day.year),
              (1...12).contains(day.month),
              (1...Month(year: day.year, month: day.month).numberOfDays).contains(day.day) else { return nil }
        return day
    }
}

extension MoodStore {
    /// Adds the days from a file. Where the phone already has something different, it is kept
    /// unless `replacing` is true. Nothing is ever removed.
    func add(_ file: MoodImport, replacing: Bool) {
        var moods: [Day: [Mood]] = [:], notes: [Day: String] = [:]
        for (day, entry) in file.days {
            if !entry.moods.isEmpty, replacing || self.moods(on: day).isEmpty { moods[day] = entry.moods }
            if !entry.note.isEmpty, replacing || note(on: day).isEmpty { notes[day] = entry.note }
        }
        put(moods: moods, notes: notes)
    }
}
