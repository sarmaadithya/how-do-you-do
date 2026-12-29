import Foundation

/// A calendar date with no time or time zone, so an entry never moves to
/// another day when you travel.
struct Day: Hashable, Comparable, Identifiable {
    let year: Int
    let month: Int
    let day: Int

    var id: String { key }

    /// Storage key, e.g. "2026-12-26".
    var key: String { String(format: "%04d-%02d-%02d", year, month, day) }

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = .current
        calendar.timeZone = .current
        calendar.firstWeekday = Calendar.current.firstWeekday
        return calendar
    }

    static var today: Day { Day(Date()) }

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    init(_ date: Date) {
        let parts = Day.calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 2000, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    /// Reads a storage key back, e.g. "2026-12-26".
    init?(key: String) {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }

    /// Noon, which exists on every day even when the clocks change.
    var date: Date {
        Day.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date()
    }

    func adding(days: Int) -> Day {
        Day(Day.calendar.date(byAdding: .day, value: days, to: date) ?? date)
    }

    static func < (a: Day, b: Day) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }
}

struct Month: Hashable, Comparable, Identifiable {
    let year: Int
    let month: Int

    var id: String { String(format: "%04d-%02d", year, month) }
    var firstDay: Day { Day(year: year, month: month, day: 1) }

    var lastDay: Day { Day(year: year, month: month, day: numberOfDays) }

    var numberOfDays: Int {
        Day.calendar.range(of: .day, in: .month, for: firstDay.date)?.count ?? 30
    }

    func adding(months: Int) -> Month {
        let index = year * 12 + (month - 1) + months
        return Month(year: index / 12, month: index % 12 + 1)
    }

    /// Rows of seven, padded with nil so each date sits under its weekday.
    func weeks(firstWeekday: Int = Day.calendar.firstWeekday) -> [[Day?]] {
        let weekday = Day.calendar.component(.weekday, from: firstDay.date)
        let blanks = (weekday - firstWeekday + 7) % 7
        var cells: [Day?] = Array(repeating: nil, count: blanks)
        cells += (1...numberOfDays).map { Day(year: year, month: month, day: $0) }
        while cells.count % 7 != 0 { cells.append(nil) }
        return stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<($0 + 7)]) }
    }

    static func < (a: Month, b: Month) -> Bool {
        (a.year, a.month) < (b.year, b.month)
    }
}
