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

    /// A list of one word, 天气 ("tiān qì", meaning "test weather"), met in one sighting of two sentences, the first a
    /// good example of it: what a read card's sentence and its translation need (the seeded "passage N" are not
    /// sentences). Replaces the whole list. The sighting has no translation, so the card's translator makes it.
    /// With `familiarity` above the first level (011 Story 10: sentence cards start at 2) the sighting is the one
    /// sentence alone, with its translation stored, so a translate card can be built before any translation is asked for.
    public func seedSentence(language: String, native: String, alsoWord: String? = nil,
                             familiarity: Familiarity = .unfamiliar) throws {
        try clear()
        let reading = Reading(pinyin: "tiān qì", pinyinPlain: "tianqi", definitions: ["test weather"])
        let entry = VocabEntry(language: language, native: native, text: "天气", readings: [reading], createdAt: .now,
                               familiarity: familiarity)
        context.insert(entry)
        let leveled = familiarity != .unfamiliar
        let occasion = Occasion(id: UUID(), text: leveled ? Self.seededSentence : Self.seededSentence + "我们明天去公园玩。",
                                cropJPEG: nil, origin: .screenshot, capturedAt: .now)
        if leveled { occasion.translation = Self.seededTranslation }
        context.insert(occasion)
        context.link(entry, occasion)
        if let alsoWord {
            let other = VocabEntry(language: language, native: native, text: alsoWord,
                                   readings: [Reading(pinyin: "", pinyinPlain: "", definitions: ["test other"])], createdAt: .now)
            context.insert(other)
            context.link(other, occasion)
        }
        try context.save()
    }

    /// `count` kept sentences ("kept 0" to "kept N-1", written a minute apart, the last the newest) for the word
    /// `text`, as `-uitest-own-sentences` seeds them (011 Story 10: the detail's list, its cap and its delete).
    public func seedOwnSentences(count: Int, of text: String, language: String, native: String) throws {
        guard let entry = try entry(for: text, language: language, native: native) else { return }
        let now = Date.now
        for i in 0..<count {
            context.insert(OwnSentence(entry: entry, text: "kept \(i)", original: i % 2 == 0 ? nil : "original \(i)",
                                       kind: i % 2 == 0 ? .writeSentence : .translate, knew: true,
                                       writtenAt: now.addingTimeInterval(Double(i - count) * 60)))
        }
        try context.save()
    }

    /// A list of `count` words, each with one reading ("cè shì", meaning "test meaning N") and one sighting whose
    /// text ("passage N") and translation ("tN") are its own: what the simulator's `-uitest-seed` and the scale
    /// tests use to make the list large, and what practice's flows ask.
    /// Does nothing when the list already holds the first of them, so a relaunch does not seed twice; with
    /// `replacing`, the whole list (and its practice answers) is cleared first so a flow starts from the same words.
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

extension VocabularyStore {
    /// Writes a store file in the schema before the current one, holding `count` words ("测试N") that each have one
    /// sighting ("passage N", translated "tN"): what an earlier build left on disk. The simulator's
    /// `-uitest-seed-from earlier` places it where the app's old store lived, so opening the app runs the real move
    /// and migration. Replaces any file already at `url`.
    public static func writeEarlierSchemaStore(at url: URL, count: Int, language: String, native: String) throws {
        let schema = Schema(versionedSchema: SchemaV2.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(storeName, schema: schema, url: url))
        let context = ModelContext(container)
        for i in 0..<count {
            let entry = SchemaV2.WordEntry(language: language, native: native, text: "测试\(i)", readings: [],
                                           createdAt: Date(timeIntervalSince1970: Double(i)))
            context.insert(entry)
            let occasion = SchemaV2.Occasion(id: UUID(), text: "passage \(i)", reading: nil, cropJPEG: nil,
                                             origin: .screenshot, capturedAt: Date(timeIntervalSince1970: Double(i)))
            occasion.translation = "t\(i)"
            context.insert(occasion)
            occasion.entries.append(entry)
            entry.sightingCount += 1
        }
        try context.save()
    }
}
#endif
