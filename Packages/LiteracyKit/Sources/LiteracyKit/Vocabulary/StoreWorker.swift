import Foundation
import SwiftData

/// The store work that touches many rows, run on its own context off the main actor: collecting a capture and looking up stored translations.
@ModelActor
actor StoreWorker {
    /// Fetches issued so far. Tests use it to check that a capture costs a fixed number of queries.
    private(set) var fetches = 0
    /// Saves of `setTranslations` so far. Tests check that a batch costs one.
    private(set) var saves = 0
    /// Rows of words the list queries have loaded so far. Tests check that a search loads only the matches.
    private(set) var rowsRead = 0
    /// What a search needs of each word, decoded once. `readings` never change after a word is stored, so a search
    /// reads no row it does not show. Rebuilt on every search to hold exactly the words that are stored.
    private var searchKeys: [ListKey: [PersistentIdentifier: (text: String, readings: [Reading])]] = [:]
    private struct ListKey: Hashable { let language: String, native: String }

    /// How many jobs ran on the main thread. Tests assert it stays 0. A `@ModelActor` runs each job on the thread
    /// that enqueued it, so a call from the main actor would run there. `VocabularyStore` calls the worker
    /// through a detached task (see `VocabularyStore.offMain`).
    private(set) var mainThreadRuns = 0
    func noteThread() { if pthread_main_np() != 0 { mainThreadRuns += 1 } }

    /// See `VocabularyStore.collect`. Existing words and already-stored passages are each read in one query.
    func collect(_ occasions: [NewOccasion], language: any LearningLanguage, native: String) throws -> CollectionSummary {
        noteThread()
        let languageID = language.id
        let fresh = NewOccasion.storable(occasions, in: language)
        let ids = fresh.map(\.0.id)
        let knownIDs = Set(try fetch(FetchDescriptor<Occasion>(predicate: #Predicate { ids.contains($0.id) }),
                                     only: [\.id]).map(\.id))
        fetches += 1
        var storedTexts = try modelContext.storedTexts(fresh.map(\.0.text), language: languageID, native: native)
        let wordTexts = Set(fresh.flatMap { $0.1.map(\.text) })
        var entries = Dictionary(uniqueKeysWithValues: try fetch(FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == languageID && $0.nativeRaw == native && wordTexts.contains($0.text)
        })).map { ($0.text, $0) })

        var touched = Set<String>()
        var created = Set<String>()
        // A repeated screenshot passage is one sighting. Every keyboard insertion is one sighting.
        for (new, words) in fresh where !knownIDs.contains(new.id) && (new.origin == .keyboard || new.origin == .wordOfTheHour || !storedTexts.contains(new.text)) {
            let occasion = Occasion(id: new.id, text: new.text, reading: new.reading, translation: new.translation,
                                    cropJPEG: new.cropJPEG, origin: new.origin, capturedAt: new.capturedAt, numbers: new.numbers)
            modelContext.insert(occasion)
            storedTexts.insert(new.text)
            var linked = Set<String>()
            for word in words where linked.insert(word.text).inserted {
                let entry: VocabEntry
                if let existing = entries[word.text] {
                    entry = existing
                } else {
                    entry = VocabEntry(language: languageID, native: native, text: word.text,
                                       readings: word.readings, createdAt: new.capturedAt)
                    modelContext.insert(entry)
                    entries[word.text] = entry
                    created.insert(word.text)
                }
                modelContext.link(entry, occasion)
                touched.insert(word.text)
            }
        }
        try modelContext.save()
        return CollectionSummary(wordTexts: touched, newTexts: created)
    }

    /// See `VocabularyStore.translations(forPassages:)`: reads each sighting's text and translation, then the list
    /// each belongs to for the few that match by text. (A join on the entries inside the query costs more as the
    /// list grows than reading the relationship of the matches.)
    func translations(forPassages texts: [String], language: String, native: String) throws -> [String: String] {
        noteThread()
        let descriptor = FetchDescriptor<Occasion>(predicate: #Predicate { occasion in
            occasion.translation != nil && texts.contains(occasion.text)
        })
        var found: [String: String] = [:]
        for occasion in try fetch(descriptor) where occasion.translation != nil {
            guard occasion.entries.contains(where: { $0.language == language && $0.native == native }) else { continue }
            found[occasion.text] = occasion.translation
        }
        return found
    }

    /// See `VocabularyStore.listItems`.
    func listItems(in language: any LearningLanguage, native: String, list: WordList?, familiarity: Familiarity?,
                   matching query: String?, sort: EntrySort, words: [String]?) throws -> [EntryListItem] {
        noteThread()
        var words = words
        if let query = query?.trimmingCharacters(in: .whitespaces), !query.isEmpty {
            let matched = try matchingTexts(query, in: language, native: native)
            words = words.map { allowed in Set(allowed).intersection(matched).map { $0 } } ?? matched
        }
        let descriptor = VocabEntry.listDescriptor(language: language.id, native: native, list: list, familiarity: familiarity,
                                                   sort: sort, words: words)
        fetches += 1
        let entries = try modelContext.fetch(descriptor)
        rowsRead += entries.count
        let levels = language.levels(of: entries.map(\.text))
        return entries.map { EntryListItem($0, level: levels[$0.text]) }
    }

    /// The stored words of the list `language` says match `query`. It needs the readings, so it cannot be a
    /// predicate. Only words not seen by an earlier search are loaded.
    private func matchingTexts(_ query: String, in language: any LearningLanguage, native: String) throws -> [String] {
        let languageID = language.id
        let ids = try modelContext.fetchIdentifiers(FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == languageID && $0.nativeRaw == native
        }))
        let key = ListKey(language: languageID, native: native)
        var known = searchKeys[key] ?? [:]
        let missing = ids.filter { known[$0] == nil }
        if !missing.isEmpty {
            fetches += 1
            let loaded = try modelContext.fetch(FetchDescriptor<VocabEntry>(predicate: #Predicate {
                missing.contains($0.persistentModelID)
            }))
            rowsRead += loaded.count
            for entry in loaded { known[entry.persistentModelID] = (entry.text, entry.readings) }
        }
        let stored = Set(ids)
        known = known.filter { stored.contains($0.key) }
        searchKeys[key] = known
        return ids.compactMap { known[$0] }
            .filter { language.matches(query: query, text: $0.text, readings: $0.readings) }
            .map(\.text)
    }

    /// See `VocabularyStore.setTranslationsInBackground`: the sightings in one query, then one save.
    /// Returns the saved sightings' identifiers so the main context can update the ones it has loaded.
    func setTranslations(_ translations: [UUID: String]) throws -> [PersistentIdentifier] {
        noteThread()
        let ids = Array(translations.keys)
        let found = try fetch(FetchDescriptor<Occasion>(predicate: #Predicate { ids.contains($0.id) }))
        for occasion in found { occasion.translation = translations[occasion.id] }
        saves += 1
        try modelContext.save()
        return found.map(\.persistentModelID)
    }

    /// See `VocabularyStore.capturedPhrases`: one limited query, with each word's sightings prefetched.
    func capturedPhrases(language: String, native: String, limit: Int,
                         longestSentence: Int) throws -> [CapturedPhrase] {
        noteThread()
        var descriptor = VocabEntry.listDescriptor(language: language, native: native, list: nil, familiarity: nil, sort: .newest,
                                                   words: nil)
        descriptor.fetchLimit = limit
        descriptor.relationshipKeyPathsForPrefetching = [\.occasions]
        fetches += 1
        var phrases: [CapturedPhrase] = []
        for entry in try modelContext.fetch(descriptor) {
            if let reading = entry.readings.first?.pinyin { phrases.append(CapturedPhrase(text: entry.text, reading: reading)) }
            for occasion in entry.occasions {
                guard let reading = occasion.reading, occasion.text.count <= longestSentence else { continue }
                phrases.append(CapturedPhrase(text: occasion.text, reading: reading))
            }
        }
        return phrases
    }

    /// See `VocabularyStore.removeOccasionInBackground`.
    func removeOccasion(_ id: UUID) throws -> [String] {
        noteThread()
        return try modelContext.removeOccasion(id)
    }

    /// See `VocabularyStore.removeSighting`.
    func removeSighting(_ id: UUID) throws -> (unstored: [String], removed: [UUID]) {
        noteThread()
        return try modelContext.removeSighting(id)
    }

    /// See `VocabularyStore.removeSightings(ofTexts:)`.
    func removeSightings(ofTexts texts: [String], language: String, native: String) throws -> (unstored: [String], removed: [UUID]) {
        noteThread()
        return try modelContext.removeSightings(ofTexts: texts, language: language, native: native)
    }

    /// See `VocabularyStore.replaceTextInBackground`.
    func replaceText(occasion id: UUID, with text: String, words: [WordToken], reading: String?, language: String,
                     native: String) throws -> [String] {
        noteThread()
        return try modelContext.replaceText(occasion: id, with: text, words: words, reading: reading, language: language,
                                     native: native)
    }

    private func fetch<T: PersistentModel>(_ descriptor: FetchDescriptor<T>,
                                           only properties: [PartialKeyPath<T>] = []) throws -> [T] {
        var descriptor = descriptor
        if !properties.isEmpty { descriptor.propertiesToFetch = properties }
        fetches += 1
        return try modelContext.fetch(descriptor)
    }
}

extension ModelContext {
    /// The stored passages among `texts` in the list for `language` → `native`.
    func storedPassages(_ texts: [String], language: String, native: String) -> FetchDescriptor<Occasion> {
        let wordOfTheHour = CaptureOrigin.wordOfTheHour.rawValue
        return FetchDescriptor<Occasion>(predicate: #Predicate { occasion in
            texts.contains(occasion.text) && occasion.originRaw != wordOfTheHour
                && occasion.entries.contains { $0.languageRaw == language && $0.nativeRaw == native }
        })
    }

    /// Which of `texts` are already stored as a passage of the list: one query, reading only each text.
    func storedTexts(_ texts: [String], language: String, native: String) throws -> Set<String> {
        var descriptor = storedPassages(texts, language: language, native: native)
        descriptor.propertiesToFetch = [\.text]
        return Set(try fetch(descriptor).map(\.text))
    }

    /// Adds a sighting of `entry` in `occasion` from the occasion's side, so the word's other sightings are not loaded.
    func link(_ entry: VocabEntry, _ occasion: Occasion) {
        occasion.entries.append(entry)
        entry.sightingCount += 1
    }
}
