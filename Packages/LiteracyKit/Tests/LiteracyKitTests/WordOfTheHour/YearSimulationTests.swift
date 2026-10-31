import Foundation
import Testing
@testable import LiteracyKit

/// 017 Story 1's target: over a simulated year of waking hours and next taps, with captures in between, no word
/// repeats or was already in the list when chosen, and every word shown is in the list before the list opens.
/// It runs the widget's path: a reload when the timeline's last entry has passed or after a next tap
/// (collect what is due, then the timeline), the lazy collection and the list opening later.
@MainActor
struct YearSimulationTests {
    let directory = FileManager.default.temporaryDirectory.appending(path: "year-\(UUID().uuidString)")
    let order = HanWords.order(12_000)

    @Test func overAYearNoWordRepeatsOrWasListedWhenChosenAndEveryShownWordIsListedBeforeTheListOpens() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let store = try VocabularyStore.inMemory()
        let language = SimplifiedChinese(dictionary: OrderedDictionary(order: order))
        let file = WordScheduleFile(url: directory.appending(path: "wordofthehour.json"))
        let key = WordSchedule.key(language: language.id, native: "en")
        let start = Date(timeIntervalSince1970: 1_704_067_200) // 2024-01-01 00:00 UTC
        let clock = FakeWallClock(start)
        let hours = WordOfTheHourSettings(defaults: UserDefaults(suiteName: "year-\(UUID().uuidString)")!)
        let service = WordOfTheHourService(file: file, store: store, language: language, native: "en", clock: clock, hours: hours)
        let rankOf = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })

        var timeline: [WordTimelineEntry] = []
        var reloadAt = Date.distantPast
        var seen = Set<UUID>()
        var chosen = Set<String>()
        var frontier = -1
        var shownLog: [ScheduledWord] = []
        var verified = 0
        var taps = 0, captures = 0, lazyGaps = 0
        var repeated = false, wasListed = false, notListedOnOpen = false, ranOut = false

        /// The new schedule entries: chosen once, and not in the list at the moment they were chosen. A word the list
        /// held would have a sighting besides the entry's own.
        func recordChoices() throws {
            for entry in file.read().pairs[key]?.entries ?? [] where seen.insert(entry.id).inserted {
                if !chosen.insert(entry.word).inserted { repeated = true }
                frontier = max(frontier, rankOf[entry.word] ?? 0)
                let found = try store.entry(for: entry.word, language: language.id, native: "en")
                if let found, !(found.occasions.count == 1 && found.occasions.first?.id == entry.id) { wasListed = true }
            }
        }
        /// What the widget does when WidgetKit asks for a timeline.
        func reload() async throws {
            try await service.collectDue()
            timeline = try await service.timeline()
            reloadAt = try #require(timeline.last).date
            try recordChoices()
        }
        /// The waking hours changed: the words planned for later were never shown and may be chosen again.
        func changeHours(lastHour: Int) async throws {
            let dropped = (file.read().pairs[key]?.entries ?? []).filter { $0.date > clock.now }.map(\.word)
            hours.lastHour = lastHour
            try await service.resetFuture()
            chosen.subtract(dropped)
            try await reload()
        }
        func capture(_ words: [String], _ text: String) async throws {
            try await store.collect([Words.occasion(language.segmenter.tokens(words), text: text)])
            captures += 1
        }
        func openList() async throws {
            lazyGaps += try shownLog[verified...].filter { shown in
                try store.entry(for: shown.word, language: language.id, native: "en")?.occasions.contains { $0.id == shown.id } != true
            }.count
            try await service.collectDue()
            for shown in shownLog[verified...] {
                let entry = try store.entry(for: shown.word, language: language.id, native: "en")
                if entry?.occasions.contains(where: { $0.id == shown.id }) != true { notListedOnOpen = true }
            }
            verified = shownLog.count
        }

        for day in 0..<365 {
            if day == 120 { try await changeHours(lastHour: 20) }
            if day == 240 { try await changeHours(lastHour: 22) }
            for hour in 6..<24 {
                clock.now = start.addingTimeInterval(Double(day * 24 + hour) * 3600 + 30)
                if clock.now >= reloadAt { try await reload() }
                func display() {
                    if let word = timeline.last(where: { $0.date <= clock.now })?.word, shownLog.last?.id != word.id { shownLog.append(word) }
                }
                display()
                if (day * 7 + hour * 3) % 11 == 0 {
                    guard let word = try await service.next() else { ranOut = true; continue }
                    taps += 1
                    try recordChoices()
                    try await reload()
                    display()
                    #expect(timeline.first?.word.id == word.id, "the next word is the one shown now")
                }
                if hour == 11, day % 3 == 0 {
                    // The words the picker would take next, and now and then one already planned for later today.
                    var words = order[(frontier + 1)...(frontier + 3)].map { $0 }
                    if day % 5 == 0, let later = timeline.last, later.date > clock.now { words.append(later.word.word) }
                    try await capture(words, "capture \(day)")
                }
                if hour == 13 { try await openList() }
            }
        }
        try await openList()

        #expect(!ranOut, "the order is long enough for a year")
        #expect(!repeated, "no word repeated")
        #expect(!wasListed, "no word was in the list when chosen")
        #expect(!notListedOnOpen, "every shown word was in the list when the list opened")
        #expect(lazyGaps > 1_000, "the lazy path was used: \(lazyGaps) shown words waited for the list")
        #expect(taps > 300 && captures > 100 && chosen.count > 5_000, "\(taps) taps, \(captures) captures, \(chosen.count) words")
        #expect(verified == shownLog.count && shownLog.count >= chosen.count - 30)
    }
}
