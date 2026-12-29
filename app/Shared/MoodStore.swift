import Foundation
import Observation

struct MoodStat: Identifiable, Equatable {
    let mood: Mood
    /// Days on which this mood was picked.
    let daysFelt: Int
    /// Share of all logged days, 0...1. A day with several moods is split
    /// evenly between them, so every day counts the same.
    let share: Double
    var id: String { mood.id }
}

/// Holds every entry and saves it to a small JSON file on the phone.
@Observable
final class MoodStore {
    private(set) var entries: [String: [Mood]] = [:]
    private(set) var notes: [String: String] = [:]
    private(set) var today = Day.today
    private(set) var saveFailed = false

    /// When each day last changed. Lets the iPhone and the watch agree on the newest version.
    @ObservationIgnored private(set) var stamps: [String: Double] = [:]
    /// Called after a change made here is saved.
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private let fileURL: URL
    /// Notes live beside the moods in a file of their own.
    @ObservationIgnored private var notesURL: URL {
        fileURL.deletingLastPathComponent().appendingPathComponent("notes.json")
    }

    @ObservationIgnored private var stampsURL: URL {
        fileURL.deletingLastPathComponent().appendingPathComponent("stamps.json")
    }

    init(fileURL: URL = MoodStore.defaultURL) {
        self.fileURL = fileURL
        load()
    }

    static let appGroup = "group.com.adithyasarma.moodtracker"

    /// The iPhone app and its widgets share one folder. The watch keeps its own copy.
    static var defaultURL: URL {
        let own = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("moods.json")
        #if os(watchOS)
        return own
        #else
        guard let shared = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroup) else { return own }
        let library = shared.appendingPathComponent("Library/Application Support/moods.json")
        // Build 8 used the top of the shared folder, so look there as well.
        moveIntoSharedFolder(from: shared.appendingPathComponent("moods.json"), to: library)
        moveIntoSharedFolder(from: own, to: library)
        return library
        #endif
    }

    /// Up to version 1.4 the app kept its files to itself. Move them once, keeping the
    /// originals under another name. Days already in the shared folder win.
    static func moveIntoSharedFolder(from own: URL, to shared: URL) {
        let files = FileManager.default
        func merge<Value: Codable>(_ name: String, read: (Data) -> [String: Value]?) {
            let old = own.deletingLastPathComponent().appendingPathComponent(name)
            let new = shared.deletingLastPathComponent().appendingPathComponent(name)
            guard let data = try? Data(contentsOf: old), let values = read(data) else { return }
            try? files.createDirectory(at: new.deletingLastPathComponent(), withIntermediateDirectories: true)
            let current = (try? Data(contentsOf: new)).flatMap(read) ?? [:]
            guard let merged = try? JSONEncoder().encode(values.merging(current) { _, new in new }),
                  (try? merged.write(to: new, options: .atomic)) != nil else { return }
            let kept = old.deletingPathExtension().appendingPathExtension("before-sharing.json")
            try? files.removeItem(at: kept)
            try? files.moveItem(at: old, to: kept)
        }
        merge("moods.json", read: decodeMoods)
        merge("stamps.json") { try? JSONDecoder().decode([String: Double].self, from: $0) }
        merge("notes.json") { try? JSONDecoder().decode([String: String].self, from: $0) }
    }

    /// Reads both the current format and version 1, which kept a single mood per day.
    private static func decodeMoods(_ data: Data) -> [String: [Mood]]? {
        let decoder = JSONDecoder()
        return (try? decoder.decode([String: [Mood]].self, from: data))
            ?? (try? decoder.decode([String: Mood].self, from: data))?.mapValues { [$0] }
    }

    func moods(on day: Day) -> [Mood] { entries[day.key] ?? [] }

    /// Adds or removes one mood. Future days are ignored.
    func toggle(_ mood: Mood, on day: Day) {
        guard day <= today else { return }
        var chosen = Set(moods(on: day))
        if chosen.remove(mood) == nil { chosen.insert(mood) }
        entries[day.key] = chosen.isEmpty ? nil : Mood.allCases.filter(chosen.contains)
        stamps[day.key] = Date().timeIntervalSince1970
        save()
        onChange?()
    }

    /// Reads the files again, in case a widget changed them.
    func reload() { load() }

    // MARK: Syncing

    /// The last week, as plain values that can travel to the other device.
    func recentDays() -> [String: Any] {
        var days: [String: Any] = [:]
        for back in 0..<7 {
            let key = today.adding(days: -back).key
            guard entries[key] != nil || stamps[key] != nil else { continue }
            days[key] = ["moods": (entries[key] ?? []).map(\.rawValue), "stamp": stamps[key] ?? 1]
        }
        return days
    }

    /// Takes over days that changed more recently on the other device.
    /// Returns true if anything here changed.
    @discardableResult
    func merge(_ days: [String: Any]) -> Bool {
        var changed = false
        for (key, value) in days {
            guard Day(key: key) != nil, let value = value as? [String: Any],
                  let names = value["moods"] as? [String], let stamp = value["stamp"] as? Double,
                  stamp > stamps[key] ?? (entries[key] == nil ? 0 : 1) else { continue }
            let moods = Mood.allCases.filter { names.contains($0.rawValue) }
            entries[key] = moods.isEmpty ? nil : moods
            stamps[key] = stamp
            changed = true
        }
        if changed { save() }
        return changed
    }

    func note(on day: Day) -> String { notes[day.key] ?? "" }

    /// An empty note is removed. Future days are ignored.
    func setNote(_ text: String, on day: Day) {
        guard day <= today, text != note(on: day) else { return }
        let isBlank = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        notes[day.key] = isBlank ? nil : text
        save(notes, to: notesURL)
        onChange?()
    }

    /// Writes many days at once, after keeping a copy of how things were.
    func put(moods: [Day: [Mood]], notes: [Day: String]) {
        guard !moods.isEmpty || !notes.isEmpty else { return }
        for url in [fileURL, notesURL] {
            let copy = url.deletingPathExtension().appendingPathExtension("before-import.json")
            try? Data(contentsOf: url).write(to: copy, options: .atomic)
        }
        let now = Date().timeIntervalSince1970
        for (day, value) in moods where day <= today {
            entries[day.key] = value
            stamps[day.key] = now
        }
        for (day, text) in notes where day <= today { self.notes[day.key] = text }
        save(self.notes, to: notesURL)
        save()
        onChange?()
    }

    /// Call when the app opens or midnight passes.
    func refreshToday() {
        let now = Day.today
        if now != today { today = now }
    }

    // MARK: Stats

    func stats(in month: Month) -> [MoodStat] { stats(in: month.firstDay...month.lastDay) }
    func stats(inYear year: Int) -> [MoodStat] { stats(in: Self.days(ofYear: year)) }
    func daysLogged(in month: Month) -> Int { daysLogged(in: month.firstDay...month.lastDay) }
    func daysLogged(inYear year: Int) -> Int { daysLogged(in: Self.days(ofYear: year)) }

    static func days(ofYear year: Int) -> ClosedRange<Day> {
        Day(year: year, month: 1, day: 1)...Day(year: year, month: 12, day: 31)
    }

    func daysLogged(in days: ClosedRange<Day>) -> Int {
        let keys = days.lowerBound.key...days.upperBound.key
        return entries.keys.filter(keys.contains).count
    }

    var firstLoggedDay: Day? { entries.keys.min().flatMap(Day.init(key:)) }

    /// Every day with a mood or a note, oldest first.
    var daysWithContent: [Day] {
        Set(entries.keys).union(notes.keys).compactMap(Day.init(key:)).sorted()
    }

    /// Moods that occurred, largest share first.
    func stats(in days: ClosedRange<Day>) -> [MoodStat] {
        let keys = days.lowerBound.key...days.upperBound.key
        var felt: [Mood: Int] = [:]
        var weight: [Mood: Double] = [:]
        var total = 0.0
        for (key, moods) in entries where keys.contains(key) && !moods.isEmpty {
            total += 1
            for mood in moods {
                felt[mood, default: 0] += 1
                weight[mood, default: 0] += 1 / Double(moods.count)
            }
        }
        let stats = Mood.allCases.compactMap { mood -> MoodStat? in
            guard let days = felt[mood], let part = weight[mood] else { return nil }
            return MoodStat(mood: mood, daysFelt: days, share: part / total)
        }
        return stats.sorted { $0.share > $1.share }
    }

    // MARK: Saving

    private func load() {
        let decoder = JSONDecoder()
        if let data = try? Data(contentsOf: notesURL) {
            if let saved = try? decoder.decode([String: String].self, from: data) {
                notes = saved
            } else {
                setAside(notesURL)
            }
        }
        if let data = try? Data(contentsOf: stampsURL) {
            stamps = (try? decoder.decode([String: Double].self, from: data)) ?? [:]
        }
        guard let data = try? Data(contentsOf: fileURL) else { return }
        if let saved = try? decoder.decode([String: [Mood]].self, from: data) {
            // Older versions had the moods in another order.
            entries = saved.mapValues { moods in Mood.allCases.filter(moods.contains) }
        } else if let old = try? decoder.decode([String: Mood].self, from: data) {
            // Version 1 kept a single mood per day. Convert it and keep the original.
            let copy = fileURL.deletingLastPathComponent().appendingPathComponent("moods-v1.json")
            try? data.write(to: copy, options: .atomic)
            entries = old.mapValues { [$0] }
            save()
        } else {
            setAside(fileURL)
        }
    }

    /// Keeps an unreadable file instead of overwriting it on the next save.
    private func setAside(_ url: URL) {
        let backup = url.deletingPathExtension()
            .appendingPathExtension("damaged-\(Int(Date().timeIntervalSince1970)).json")
        try? FileManager.default.moveItem(at: url, to: backup)
    }

    private func save() {
        save(entries, to: fileURL)
        save(stamps, to: stampsURL)
    }

    private func save(_ value: some Encodable, to url: URL) {
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
            try encoder.encode(value).write(to: url, options: .atomic)
            saveFailed = false
        } catch {
            saveFailed = true
        }
    }
}
