import Foundation

extension VocabularyStore {
    /// A list of `count` words, each with one reading ("cè shì", meaning "test meaning N") and one sighting whose
    /// text ("passage N") and translation ("tN") are its own: what the simulator's `-uitest-seed` and the scale
    /// tests use to make the list large, and what practice's flows ask.
    /// Does nothing when the list already holds the first of them, so a relaunch does not seed twice.
    public func seed(_ count: Int, language: String, native: String) throws {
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
