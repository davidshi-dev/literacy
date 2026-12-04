import Foundation

/// The To Learn words that contain a part (022 Story 1: tapping a part in a breakdown).
public struct PartIndex: Sendable {
    private let store: VocabularyStore
    private let language: any LearningLanguage
    private let native: String

    public init(store: VocabularyStore, language: any LearningLanguage, native: String) {
        self.store = store
        self.language = language
        self.native = native
    }

    /// The To Learn words other than `shown`, sorted, with a character that is `part` or built from it. One store-worker query, then dictionary
    /// lookups, all off the main actor. Empty if the language has no breakdowns.
    public func words(containing part: CharacterBreakdown.Part, except shown: String? = nil) async throws -> [String] {
        try await words(containing: part.identity, except: shown)
    }

    /// The identities of the parts that the To Learn words' characters are built from, and those characters themselves
    /// (as `words(containing:)` counts them). One store-worker query, then lookups off the main actor.
    public func partsInUse() async throws -> Set<String> {
        let toLearn = try await store.toLearnWords(language: language.id, native: native)
        let language = language
        return await Task.detached(priority: .userInitiated) {
            var used: Set<String> = []
            var seen: Set<String> = []
            for word in toLearn {
                for found in language.breakdown(of: word) ?? [] where seen.insert(found.character).inserted {
                    used.insert(found.character)
                    used.formUnion(found.breakdown?.parts.map(\.identity) ?? [])
                }
            }
            return used
        }.value
    }

    /// As above for a part's identity (`CharacterBreakdown.Part.identity`): ⺮ and 竹 are one part.
    public func words(containing part: String, except shown: String? = nil) async throws -> [String] {
        let toLearn = try await store.toLearnWords(language: language.id, native: native)
        let language = language
        return await Task.detached(priority: .userInitiated) {
            var hasPart: [String: Bool] = [:]   // each distinct character is looked up once
            return toLearn.filter { word in
                word != shown &&
                (language.breakdown(of: word) ?? []).contains { found in
                    if hasPart[found.character] == nil {
                        hasPart[found.character] = found.character == part
                            || (found.breakdown?.parts.contains { $0.identity == part } ?? false)
                    }
                    return hasPart[found.character] == true
                }
            }.sorted()
        }.value
    }
}

extension PartIndex {
    /// The meaning (first gloss) of each part that the To Learn words' characters are built from. Parts with no gloss are left out.
    public func partMeanings() async throws -> [String: String] {
        let toLearn = try await store.toLearnWords(language: language.id, native: native)
        let language = language
        return await Task.detached(priority: .userInitiated) {
            var meanings: [String: String] = [:]
            var seen: Set<String> = []   // a character's parts are looked up once
            for word in toLearn {
                for found in language.breakdown(of: word) ?? [] where seen.insert(found.character).inserted {
                    for part in found.breakdown?.parts ?? [] where meanings[part.identity] == nil {
                        if let gloss = part.gloss { meanings[part.identity] = gloss }
                    }
                }
            }
            return meanings
        }.value
    }
}
