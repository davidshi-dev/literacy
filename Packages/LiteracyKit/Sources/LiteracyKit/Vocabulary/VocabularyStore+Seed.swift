#if DEBUG
import Foundation
import SwiftData

extension VocabularyStore {
    /// Each object on its own: a batch delete of words is refused while sightings still link to them.
    private func clear() throws {
        try context.fetch(FetchDescriptor<PracticeAnswer>()).forEach(context.delete)
        try context.fetch(FetchDescriptor<VocabEntry>()).forEach(context.delete)
        try context.fetch(FetchDescriptor<Occasion>()).forEach(context.delete)
        try context.save()
    }

    /// The first sentence of `seedSentence`'s sighting, the one a read card shows.
    public static let seededSentence = "今天天气很好。"
    /// The stored translation of `seedSentence`'s sighting when it is seeded above the first level.
    public static let seededTranslation = "The weather is nice today."

    /// A list of one word, 天气 ("tiān qì", meaning "test weather"), met in one sighting of two sentences. The first is a
    /// good example of it. A read card's sentence and its translation need this (the seeded "passage N" are not
    /// sentences). It replaces the whole list. The sighting has no translation, so the card's translator makes it.
    /// With `familiarity` above the first level (011 Story 10: sentence cards start at 2) the sighting is the one
    /// sentence alone, with its translation stored, so a translate card can be built before any translation is asked for.
    public func seedSentence(language: String, native: String, alsoWords: [String] = [],
                             familiarity: Familiarity = .unfamiliar, due: Bool = false) throws {
        try clear()
        let reading = Reading(pinyin: "tiān qì", pinyinPlain: "tianqi", definitions: ["test weather"])
        let entry = VocabEntry(language: language, native: native, text: "天气", readings: [reading], createdAt: .now,
                               familiarity: familiarity)
        if due { entry.dueAt = .distantPast }   // a due word, as a talk or card session picks them
        context.insert(entry)
        let leveled = familiarity != .unfamiliar
        let occasion = Occasion(id: UUID(), text: leveled ? Self.seededSentence : Self.seededSentence + "我们明天去公园玩。",
                                cropJPEG: nil, origin: .screenshot, capturedAt: .now)
        if leveled { occasion.translation = Self.seededTranslation }
        context.insert(occasion)
        context.link(entry, occasion)
        for alsoWord in alsoWords {
            let other = VocabEntry(language: language, native: native, text: alsoWord,
                                   readings: [Reading(pinyin: "", pinyinPlain: "", definitions: ["test other"])], createdAt: .now)
            context.insert(other)
            context.link(other, occasion)
        }
        try context.save()
    }

    /// A year of history for the progress report (020), built from `now` so this week's numbers are the same on any day:
    /// a word met and created in each of the 51 weeks before this one (odd weeks at "know", even weeks unfamiliar), and
    /// this week: 升级 (created 3 weeks ago, answered right, moved from recognize to know), 难词 (answered wrong, stays
    /// unfamiliar) and 新词 (created now), the three met in one sighting. So this week reads 1 new word, 1 moved up, 50%
    /// right, 2 cards answered, 2 words practised, 3 words met and coverage 33%. It replaces the whole list.
    /// The week's events sit seconds after Monday 00:00, so a run in the first seconds of a Monday would be wrong.
    public func seedProgress(language: String, native: String, now: Date = .now, calendar: Calendar = .current) throws {
        try clear()
        let calendar = ProgressReport.weekCalendar(calendar)
        let thisStart = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        func weeks(ago: Int, seconds: TimeInterval) -> Date {
            (calendar.date(byAdding: .weekOfYear, value: -ago, to: thisStart) ?? thisStart).addingTimeInterval(seconds)
        }
        func word(_ text: String, at date: Date, level: Familiarity = .unfamiliar, run: Int = 0) -> VocabEntry {
            let entry = VocabEntry(language: language, native: native, text: text,
                                   readings: [Reading(pinyin: "", pinyinPlain: "", definitions: ["test"])], createdAt: date,
                                   familiarity: level)
            entry.run = run
            context.insert(entry)
            return entry
        }
        func sighting(_ entries: [VocabEntry], at date: Date) {
            let occasion = Occasion(id: UUID(), text: "passage", cropJPEG: nil, origin: .screenshot, capturedAt: date)
            context.insert(occasion)
            entries.forEach { context.link($0, occasion) }
        }
        for ago in 1...51 {
            let date = weeks(ago: ago, seconds: 3600)
            let level: Familiarity = ago.isMultiple(of: 2) ? .unfamiliar : .know
            sighting([word("旧词\(ago)", at: date, level: level, run: Scheduler.startingRun(of: level))], at: date)
        }
        let up = word("升级", at: weeks(ago: 3, seconds: 3600), level: .know, run: 3)
        let hard = word("难词", at: weeks(ago: 3, seconds: 3600))
        let new = word("新词", at: thisStart.addingTimeInterval(1))
        sighting([up, hard], at: weeks(ago: 3, seconds: 3600))
        sighting([up, hard, new], at: thisStart.addingTimeInterval(2))
        context.insert(PracticeAnswer(entry: up, answeredAt: thisStart.addingTimeInterval(3), kind: .read, correct: true,
                                      familiarityAfter: .know))
        context.insert(PracticeAnswer(entry: hard, answeredAt: thisStart.addingTimeInterval(4), kind: .read, correct: false,
                                      familiarityAfter: .unfamiliar))
        try context.save()
    }

    /// A list of `count` words, each with one reading ("cè shì", meaning "test meaning N") and one sighting whose
    /// text ("passage N") and translation ("tN") are its own. The simulator's `-uitest-seed`, the scale
    /// tests and practice's flows use it to make the list large.
    /// It does nothing if the list already holds the first of them, so a relaunch does not seed twice. With
    /// `replacing`, the whole list (and its practice answers) is cleared first, so a flow starts from the same words.
    public func seed(_ count: Int, language: String, native: String, replacing: Bool = false) throws {
        if replacing { try clear() }
        guard try entry(for: "测试0", language: language, native: native) == nil else { return }
        for i in 0..<count {
            let reading = Reading(pinyin: "cè shì", pinyinPlain: "ceshi", definitions: ["test meaning \(i)"])
            let entry = VocabEntry(language: language, native: native, text: "测试\(i)", readings: [reading], createdAt: .now)
            context.insert(entry)
            let occasion = Occasion(id: UUID(), text: "passage \(i)", cropJPEG: nil, origin: .screenshot, capturedAt: .now)
            occasion.translation = "t\(i)"
            context.insert(occasion)
            context.link(entry, occasion)
        }
        try context.save()
    }
}
#endif
