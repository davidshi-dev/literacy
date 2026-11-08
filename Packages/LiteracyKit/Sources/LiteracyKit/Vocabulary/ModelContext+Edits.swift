import Foundation
import SwiftData

/// The edits a sighting's words and text go through, on whichever context runs them: the main one for the word
/// sheet and reports, the store worker's for a capture's re-read, which corrects many passages.
extension ModelContext {
    func occasion(_ id: UUID) throws -> Occasion? {
        var descriptor = FetchDescriptor<Occasion>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try fetch(descriptor).first
    }

    func wordEntry(for text: String, language: String, native: String) throws -> VocabEntry? {
        var descriptor = FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native && $0.text == text
        })
        descriptor.fetchLimit = 1
        return try fetch(descriptor).first
    }

    /// Existing entry for the word, or a new one inserted into the context.
    func findOrCreate(_ word: WordToken, language: String, native: String, at date: Date,
                      familiarity: Familiarity = .unfamiliar) throws -> (VocabEntry, isNew: Bool) {
        if let existing = try wordEntry(for: word.text, language: language, native: native) { return (existing, false) }
        let entry = VocabEntry(language: language, native: native, text: word.text, readings: word.readings,
                               createdAt: date, familiarity: familiarity)
        insert(entry)
        return (entry, true)
    }

    func unlink(_ entry: VocabEntry, _ occasion: Occasion) {
        entry.occasions.removeAll { $0.id == occasion.id }
        entry.sightingCount -= 1
    }

    /// See `VocabularyStore.correct`.
    func correct(occasion id: UUID, removing: [String], adding: [WordToken], reading: String?, language: String,
                 native: String) throws {
        guard let occasion = try occasion(id) else { return }
        if let reading { occasion.reading = reading }
        var unlinked: [VocabEntry] = []
        for text in removing {
            guard let entry = occasion.entries.first(where: { $0.text == text }) else { continue }
            unlink(entry, occasion)
            unlinked.append(entry)
        }
        for word in adding where !occasion.entries.contains(where: { $0.text == word.text }) {
            let (entry, _) = try findOrCreate(word, language: language, native: native, at: occasion.capturedAt)
            link(entry, occasion)
        }
        for entry in unlinked where entry.sightingCount == 0 {
            delete(entry)
        }
        try save()
    }

    /// See `VocabularyStore.removeOccasion`. Returns the passage text if no passage holds it any more.
    @discardableResult
    func removeOccasion(_ id: UUID) throws -> [String] {
        guard let occasion = try occasion(id) else { return [] }
        return try remove([occasion], keepingWords: false)
    }

    /// See `VocabularyStore.removeSighting`: the sighting and every other sighting of the same text that one of its
    /// words has, each word kept. Returns the ids removed, and the passage text if no passage holds it any more.
    @discardableResult
    func removeSighting(_ id: UUID) throws -> (unstored: [String], removed: [UUID]) {
        guard let occasion = try occasion(id) else { return ([], []) }
        let text = occasion.text
        let words = Set(occasion.entries.map(\.persistentModelID))
        let sameText = try fetch(FetchDescriptor<Occasion>(predicate: #Predicate { $0.text == text }))
        let gone = sameText.filter { $0.id == id || $0.entries.contains { words.contains($0.persistentModelID) } }
        let removed = gone.map(\.id)
        return (try remove(gone, keepingWords: true), removed)
    }

    /// See `VocabularyStore.removeSightings(ofTexts:)`.
    @discardableResult
    func removeSightings(ofTexts texts: [String], language: String, native: String) throws -> (unstored: [String], removed: [UUID]) {
        let wordOfTheHour = CaptureOrigin.wordOfTheHour.rawValue
        var descriptor = FetchDescriptor<Occasion>(predicate: #Predicate { occasion in
            texts.contains(occasion.text) && occasion.originRaw != wordOfTheHour
                && occasion.entries.contains { $0.languageRaw == language && $0.nativeRaw == native }
        })
        descriptor.propertiesToFetch = [\.id]
        var result: (unstored: [String], removed: [UUID]) = ([], [])
        for id in try fetch(descriptor).map(\.id) {
            let one = try removeSighting(id)
            result.unstored += one.unstored
            result.removed += one.removed
        }
        return result
    }

    /// Unlinks the occasions from their words and deletes them, and the words left with no sightings unless kept.
    private func remove(_ occasions: [Occasion], keepingWords: Bool) throws -> [String] {
        var emptied: [VocabEntry] = []
        for occasion in occasions {
            for entry in occasion.entries {
                unlink(entry, occasion)
                if entry.sightingCount == 0 { emptied.append(entry) }
            }
        }
        if !keepingWords { emptied.forEach { delete($0) } }
        occasions.forEach { delete($0) }
        try save()
        return try unstored(occasions.map(\.text))
    }

    /// Which of `texts` no stored passage has, in any list.
    func unstored(_ texts: [String]) throws -> [String] {
        var descriptor = FetchDescriptor<Occasion>(predicate: #Predicate { texts.contains($0.text) })
        descriptor.propertiesToFetch = [\.text]
        let held = Set(try fetch(descriptor).map(\.text))
        return texts.filter { !held.contains($0) }
    }

    /// See `VocabularyStore.replaceText`. Returns the texts no stored passage has any more: the passage removed, or
    /// the text this one had before.
    @discardableResult
    func replaceText(occasion id: UUID, with text: String, words: [WordToken], reading: String?, language: String,
                     native: String) throws -> [String] {
        guard let occasion = try occasion(id) else { return [] }
        if text != occasion.text, try storedTexts([text], language: language, native: native).contains(text) {
            return try removeOccasion(id)
        }
        // The old text's translation no longer applies; the new one is saved when it arrives.
        if text != occasion.text { occasion.translation = nil }
        let before = occasion.text
        occasion.text = text
        let new = Set(words.map(\.text))
        let old = occasion.entries.map(\.text)
        try correct(occasion: id, removing: old.filter { !new.contains($0) },
                    adding: words.filter { !old.contains($0.text) }, reading: reading, language: language, native: native)
        return text == before ? [] : try unstored([before])
    }
}
