import Foundation
import SwiftData

/// The practice reads and writes (011-word-practice), run on the worker's own context off the main actor. Every
/// query is limited and, for due and new words, uses an index.
extension StoreWorker {
    /// The entry with this id, read from the store now; nil when it was deleted. Each practice call uses its own
    /// context so it never sees another context's stale copy.
    private func entry(_ id: PersistentIdentifier, in context: ModelContext) -> VocabEntry? {
        var descriptor = FetchDescriptor<VocabEntry>(predicate: #Predicate { $0.persistentModelID == id })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    func practiceCounts(language: String, native: String, now: Date, dayStart: Date, newPerDay: Int) throws -> PracticeCounts {
        noteThread()
        let context = ModelContext(modelContainer)
        let (farFuture, farPast) = (Date.distantFuture, Date.distantPast)
        let due = try context.fetchCount(FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native && $0.familiarityRaw != 5 && ($0.dueAt ?? farFuture) <= now
        }))
        let newAvailable = try context.fetchCount(FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native && $0.introducedAt == nil && $0.familiarityRaw != 5
        }))
        let introducedToday = try context.fetchCount(FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native && ($0.introducedAt ?? farPast) >= dayStart
        }))
        let practisedToday = try context.fetchCount(FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native && ($0.lastAnsweredAt ?? farPast) >= dayStart
        }))
        var next = FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native && ($0.dueAt ?? farPast) > now
        }, sortBy: [SortDescriptor(\.dueAt)])
        next.fetchLimit = 1
        return PracticeCounts(dueNow: due, newLeftToday: max(0, newPerDay - introducedToday), newAvailable: newAvailable,
                              practisedToday: practisedToday, nextDueAt: try context.fetch(next).first?.dueAt)
    }

    /// The first `count` words of the language's learning order that are learnable and not in the list, from one
    /// walk of the order. Each batch of the order is checked against the list before any reading is looked up: by a
    /// count while all or none of it is listed (no row is loaded), and by loading only the matching texts otherwise.
    func unlisted(in language: any LearningLanguage, native: String, count: Int, excluding: Set<String> = []) throws -> [RankedWord] {
        noteThread()
        let context = ModelContext(modelContainer)
        let languageID = language.id
        return try language.learnableWords(after: 0, limit: count, skipping: { batch in
            let barred = Set(batch).intersection(excluding)
            let words = barred.isEmpty ? batch : batch.filter { !barred.contains($0) }
            if words.isEmpty { return barred }
            let predicate = #Predicate<VocabEntry> {
                $0.languageRaw == languageID && $0.nativeRaw == native && words.contains($0.text)
            }
            let listed = try context.fetchCount(FetchDescriptor(predicate: predicate))
            if listed == 0 { return barred }
            if listed == words.count { return Set(batch) }
            var descriptor = FetchDescriptor<VocabEntry>(predicate: predicate)
            descriptor.propertiesToFetch = [\.text]
            return barred.union(try context.fetch(descriptor).map(\.text))
        })
    }

    /// Which of `words` are in the list.
    func listed(among words: Set<String>, language: String, native: String) throws -> Set<String> {
        noteThread()
        let context = ModelContext(modelContainer)
        var descriptor = FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native && words.contains($0.text)
        })
        descriptor.propertiesToFetch = [\.text]
        return Set(try context.fetch(descriptor).map(\.text))
    }

    func dueWords(language: String, native: String, limit: Int, now: Date) throws -> [PracticeWord] {
        noteThread()
        let context = ModelContext(modelContainer)
        let farFuture = Date.distantFuture
        var descriptor = FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native && $0.familiarityRaw != 5 && ($0.dueAt ?? farFuture) <= now
        }, sortBy: [SortDescriptor(\.dueAt), SortDescriptor(\.createdAt)])
        descriptor.fetchLimit = limit
        return try context.fetch(descriptor).map(PracticeWord.init)
    }

    /// The language's new words, lowest level first (a word beyond the list after the highest level), then most
    /// seen, then oldest. `levels` is the language's batch lookup; the sort needs it, so it runs here in memory,
    /// over a light fetch (text, sighting count, created date); only the chosen entries are then loaded in full.
    func newWords(language: String, native: String, limit: Int,
                  levels: @Sendable ([String]) -> [String: Int]) throws -> [PracticeWord] {
        noteThread()
        let context = ModelContext(modelContainer)
        var light = FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native && $0.introducedAt == nil && $0.familiarityRaw != 5
        })
        light.propertiesToFetch = [\.text, \.sightingCount, \.createdAt]
        let candidates = try context.fetch(light)
        // Read each model's fields once: a sort that touches the models compares n log n times through them.
        let texts = candidates.map(\.text)
        let levelOf = levels(texts)
        let keys = candidates.indices.map { i in
            (rank: levelOf[texts[i]] ?? Int.max, seen: -candidates[i].sightingCount, created: candidates[i].createdAt, index: i)
        }
        let chosen = keys.sorted { ($0.rank, $0.seen, $0.created) < ($1.rank, $1.seen, $1.created) }
            .prefix(limit).map { candidates[$0.index] }
        var words: [PracticeWord] = []
        for candidate in chosen {
            if let full = entry(candidate.persistentModelID, in: context) { words.append(PracticeWord(full)) }
        }
        return words
    }

    /// Words in practice, the best known (highest familiarity below 5) first.
    func bestKnownWords(language: String, native: String, limit: Int) throws -> [PracticeWord] {
        noteThread()
        let context = ModelContext(modelContainer)
        var descriptor = FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native && $0.familiarityRaw != 5
        }, sortBy: [SortDescriptor(\.familiarityRaw, order: .reverse), SortDescriptor(\.createdAt)])
        descriptor.fetchLimit = limit
        return try context.fetch(descriptor).map(PracticeWord.init)
    }

    func word(id: PersistentIdentifier) -> PracticeWord? {
        noteThread()
        let context = ModelContext(modelContainer)
        return entry(id, in: context).map(PracticeWord.init)
    }

    func record(_ input: PracticeAnswerInput, ownSentence: OwnSentenceInput? = nil) throws -> AnswerOutcome {
        noteThread()
        let context = ModelContext(modelContainer)
        guard let id = input.word.entryID, let entry = entry(id, in: context) else {
            throw PracticeError.wordGone
        }
        let before = entry.familiarity
        context.insert(PracticeAnswer(entry: entry, answeredAt: input.at, kind: input.kind,
                                      correct: input.correct, isRepeat: !input.updatesMemory))
        if input.updatesMemory {
            var state = entry.memory
            // A word from before practice has no schedule yet: its run starts from the level it was given.
            if state.stability == nil { state.run = Scheduler.startingRun(of: entry.familiarity) }
            state = Scheduler.answer(state, correct: input.correct, at: input.at)
            entry.memory = state
            entry.familiarity = Scheduler.familiarity(forRun: state.run)
            entry.learningStatus = .learning
            if entry.introducedAt == nil { entry.introducedAt = input.at }
        } else {
            entry.lastAnsweredAt = input.at
        }
        if let own = ownSentence {
            context.insert(OwnSentence(entry: entry, text: own.text, original: own.original, kind: own.kind, knew: own.knew,
                                       writtenAt: own.writtenAt))
        }
        try context.save()
        return AnswerOutcome(before: before, after: entry.familiarity, memory: entry.memory)
    }

    func ownSentences(of id: PersistentIdentifier, limit: Int) throws -> OwnSentenceList {
        noteThread()
        let context = ModelContext(modelContainer)
        let belongs = #Predicate<OwnSentence> { $0.entry?.persistentModelID == id }
        var newest = FetchDescriptor<OwnSentence>(predicate: belongs, sortBy: [SortDescriptor(\.writtenAt, order: .reverse)])
        newest.fetchLimit = limit
        let items = try context.fetch(newest).map {
            OwnSentenceItem(id: $0.id, text: $0.text, original: $0.original, kind: $0.kind, knew: $0.knew, writtenAt: $0.writtenAt)
        }
        return OwnSentenceList(sentences: items, total: try context.fetchCount(FetchDescriptor<OwnSentence>(predicate: belongs)))
    }

    func deleteOwnSentence(_ id: UUID) throws {
        noteThread()
        let context = ModelContext(modelContainer)
        var one = FetchDescriptor<OwnSentence>(predicate: #Predicate { $0.id == id })
        one.fetchLimit = 1
        if let sentence = try context.fetch(one).first { context.delete(sentence) }
        try context.save()
    }

    /// How many read cards of this word were answered, not counting a wrong answer's repeat: the word's turn in its
    /// rotation through good sentences (research R9).
    func readAnswerCount(for id: PersistentIdentifier) throws -> Int {
        noteThread()
        let context = ModelContext(modelContainer)
        let read = CardKind.read.rawValue
        return try context.fetchCount(FetchDescriptor<PracticeAnswer>(predicate: #Predicate {
            $0.entry?.persistentModelID == id && $0.kindRaw == read && !$0.isRepeat
        }))
    }

    func markKnown(_ word: PracticeWord, at now: Date) throws -> MemorySnapshot {
        noteThread()
        let context = ModelContext(modelContainer)
        guard let id = word.entryID, let entry = entry(id, in: context) else { throw PracticeError.wordGone }
        let snapshot = MemorySnapshot(entry)
        entry.apply(.fullyFamiliar, at: now)
        try context.save()
        return snapshot
    }

    func restore(_ snapshot: MemorySnapshot) throws {
        noteThread()
        let context = ModelContext(modelContainer)
        guard let entry = entry(snapshot.entryID, in: context) else { throw PracticeError.wordGone }
        entry.memory = snapshot.memory
        entry.familiarity = snapshot.familiarity
        entry.learningStatus = snapshot.status
        entry.introducedAt = snapshot.introducedAt
        try context.save()
    }

    /// The sentence for a read card: the word's good sentences from its newest sightings (a latency cap), the one at
    /// its turn in the rotation (research R9), else one from the bundled corpus. nil when it has none. The sightings are found through the word's
    /// text, language and native language: a predicate on the entry's id returns only some of them.
    func passage(for id: PersistentIdentifier, language: any LearningLanguage,
                 excluding removed: Set<UUID> = []) throws -> PracticePassage? {
        noteThread()
        let context = ModelContext(modelContainer)
        guard let entry = entry(id, in: context) else { return nil }
        let good = try goodSentences(of: entry, in: context, language: language).filter { $0.sightingID.map(removed.contains) != true }
        if !good.isEmpty {
            let chosen = good[try readAnswerCount(for: id) % good.count]
            guard let sighting = chosen.wholeSighting else { return PracticePassage(text: chosen.text, translation: nil, cropJPEG: nil, sightingID: chosen.sightingID) }
            // Only the shown sentence's crop is fetched, not the examined sightings'.
            guard let sightingID = sighting.id else { return PracticePassage(text: chosen.text, translation: nil, cropJPEG: nil, sightingID: nil) }
            var crop = FetchDescriptor<Occasion>(predicate: #Predicate { $0.id == sightingID })
            crop.fetchLimit = 1
            return PracticePassage(text: chosen.text, translation: sighting.translation,
                                   cropJPEG: try context.fetch(crop).first?.cropJPEG, sightingID: chosen.sightingID)
        }
        // No good sentence of its own: the bundled corpus's, by the same rotation (research R10).
        let bank = language.exampleSentences(containing: entry.text, limit: Self.bankSentencesRotated)
        guard !bank.isEmpty else { return nil }
        return PracticePassage(text: bank[try readAnswerCount(for: id) % bank.count], translation: nil, cropJPEG: nil, sightingID: nil)
    }

    /// See `VocabularyStore.reportSighting`.
    func reportSighting(_ id: UUID) throws -> ReportSighting? {
        noteThread()
        let context = ModelContext(modelContainer)
        var found = FetchDescriptor<Occasion>(predicate: #Predicate { $0.id == id })
        found.fetchLimit = 1
        guard let occasion = try context.fetch(found).first else { return nil }
        return ReportSighting(id: id, text: occasion.text, words: PassageOrder.words(occasion.entries.map(\.text), in: occasion.text),
                              cropJPEG: occasion.cropJPEG, origin: occasion.origin)
    }

    /// The word's good sentences from its newest sightings and the sentences it was written in and known (a latency cap
    /// on each, one fetch for the written ones), best first. A "Forgot" sentence, a reading-aid one and one that is not
    /// good are not examples (Story 10). The sightings' crop images are never fetched here: a read card fetches the one
    /// it shows (`passage`), a hint shows the sentence alone.
    private func goodSentences(of entry: VocabEntry, in context: ModelContext,
                               language: any LearningLanguage) throws -> [ChosenSentence] {
        let (word, languageID, native) = (entry.text, entry.languageRaw, entry.nativeRaw)
        var descriptor = FetchDescriptor<Occasion>(predicate: #Predicate {
            $0.entries.contains { $0.text == word && $0.languageRaw == languageID && $0.nativeRaw == native }
        }, sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        descriptor.fetchLimit = Self.sightingsExamined
        descriptor.propertiesToFetch = [\.id, \.text, \.translation, \.capturedAt]
        let sightings = try context.fetch(descriptor).map {
            Sighting(text: $0.text, translation: $0.translation, capturedAt: $0.capturedAt, id: $0.id)
        }
        return ReadSentenceChooser(language: language).goodSentences(holding: word, in: sightings + (try ownExamples(of: entry, in: context)))
    }

    /// The word's "Knew" sentences other than reading-aid ones, newest first, as the chooser reads sightings.
    private func ownExamples(of entry: VocabEntry, in context: ModelContext) throws -> [Sighting] {
        ownSentenceFetches += 1
        let id = entry.persistentModelID
        let reading = CardKind.writeSentenceReading.rawValue
        var descriptor = FetchDescriptor<OwnSentence>(predicate: #Predicate {
            $0.entry?.persistentModelID == id && $0.knew && $0.kindRaw != reading
        }, sortBy: [SortDescriptor(\.writtenAt, order: .reverse)])
        descriptor.fetchLimit = Self.sightingsExamined
        return try context.fetch(descriptor).map { Sighting(text: $0.text, translation: nil, capturedAt: $0.writtenAt, id: nil) }
    }

    /// The sentences a hint can show for `word` (Story 9): its own good sentences and the bank's together, each once.
    /// A word that is not in the list (a common-word fill) has the bank's only.
    func hintSentences(for word: PracticeWord, language: any LearningLanguage) throws -> [HintSentence] {
        noteThread()
        var found: [HintSentence] = []
        if let id = word.entryID {
            let context = ModelContext(modelContainer)
            if let entry = entry(id, in: context) {
                found = try goodSentences(of: entry, in: context, language: language)
                    .map { HintSentence(text: $0.text, sightingID: $0.sightingID, translation: $0.wholeSighting?.translation) }
            }
        }
        for sentence in language.exampleSentences(containing: word.text, limit: Self.bankSentencesRotated)
        where !found.contains(where: { $0.text == sentence }) {
            found.append(HintSentence(text: sentence, sightingID: nil))
        }
        return found
    }

    /// How many of the bank's best sentences for a word the rotation turns through.
    static let bankSentencesRotated = 10

    /// How many of a word's newest sightings a read card looks at.
    static let sightingsExamined = 50

    /// First definitions of the list's most seen words other than `excluding`, for wrong choices.
    func meaningPool(language: String, native: String, excluding: PersistentIdentifier?, limit: Int) throws -> [String] {
        noteThread()
        let context = ModelContext(modelContainer)
        var descriptor = FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native
        }, sortBy: [SortDescriptor(\.sightingCount, order: .reverse), SortDescriptor(\.createdAt)])
        descriptor.fetchLimit = limit + 1
        var meanings: [String] = []
        for entry in try context.fetch(descriptor) where entry.persistentModelID != excluding {
            if let meaning = entry.readings.first?.definitions.first, !meanings.contains(meaning) { meanings.append(meaning) }
        }
        return Array(meanings.prefix(limit))
    }
}

public enum PracticeError: Error, Equatable {
    /// The word was deleted while the session was running.
    case wordGone
}

extension VocabEntry {
    /// Sets familiarity by hand or by "I know this": the run and the schedule restart from the level (research R2).
    func apply(_ level: Familiarity, at now: Date) {
        memory = Scheduler.settingFamiliarity(level, from: memory, at: now)
        familiarity = level
    }
}
