#if DEBUG
import Foundation
import SwiftData

extension VocabularyStore {
    /// A list of `count` words, each with one reading ("cè shì", meaning "test meaning N") and one sighting whose
    /// text ("passage N") and translation ("tN") are its own: what the simulator's `-uitest-seed` and the scale
    /// tests use to make the list large, and what practice's flows ask.
    /// Does nothing when the list already holds the first of them, so a relaunch does not seed twice; with
    /// `replacing`, the whole list (and its practice answers) is cleared first so a flow starts from the same words.
    public func seed(_ count: Int, language: String, native: String, replacing: Bool = false) throws {
        if replacing {
            // Each object on its own: a batch delete of words is refused while sightings still link to them.
            try context.fetch(FetchDescriptor<PracticeAnswer>()).forEach(context.delete)
            try context.fetch(FetchDescriptor<VocabEntry>()).forEach(context.delete)
            try context.fetch(FetchDescriptor<Occasion>()).forEach(context.delete)
            try context.save()
        }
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
