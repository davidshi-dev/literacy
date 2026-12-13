import Foundation
import SwiftData

/// The practice reads and writes (011), run on the worker's own context off the main actor. Every
/// query is limited. Queries for due and new words use an index.
extension StoreWorker {
    /// The entry with this id, read from the store now. Nil if it was deleted. Each practice call uses its own
    /// context, so it never sees another context's stale copy.
    private func entry(_ id: PersistentIdentifier, in context: ModelContext) throws -> VocabEntry? {
        var descriptor = FetchDescriptor<VocabEntry>(predicate: #Predicate { $0.persistentModelID == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    func practiceCounts(language: String, native: String, now: Date, dayStart: Date, newPerDay: Int) throws -> PracticeCounts {
        noteThread()
        let context = ModelContext(modelContainer)
        let farPast = Date.distantPast
        let due = try context.fetchCount(FetchDescriptor<VocabEntry>(predicate: Self.duePredicate(language: language, native: native, now: now)))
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

    /// The texts of the To Learn list for `language` → `native`: one query reading only each text.
    func toLearnTexts(language: String, native: String) throws -> Set<String> {
        noteThread()
        let context = ModelContext(modelContainer)
        let lowest = WordList.toLearn.levels.lowerBound, highest = WordList.toLearn.levels.upperBound
        var descriptor = FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native && $0.familiarityRaw >= lowest && $0.familiarityRaw <= highest
        })
        descriptor.propertiesToFetch = [\.text]
        return Set(try context.fetch(descriptor).map(\.text))
    }

    /// The first `count` words of the language's learning order that are learnable and not in the list, from one
    /// walk of the order. Each batch of the order is checked against the list before any reading is looked up: by a
    /// count if all or none of it is listed (no row is loaded), and otherwise by loading only the matching texts.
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

    /// The one definition of "due": not fully familiar, and due now (a never-scheduled word is not due).
    static func duePredicate(language: String, native: String, now: Date) -> Predicate<VocabEntry> {
        let farFuture = Date.distantFuture
        return #Predicate { $0.languageRaw == language && $0.nativeRaw == native && $0.familiarityRaw != 5 && ($0.dueAt ?? farFuture) <= now }
    }

    func dueWords(language: String, native: String, limit: Int, now: Date) throws -> [PracticeWord] {
        noteThread()
        let context = ModelContext(modelContainer)
        var descriptor = FetchDescriptor<VocabEntry>(predicate: Self.duePredicate(language: language, native: native, now: now), sortBy: [SortDescriptor(\.dueAt), SortDescriptor(\.createdAt)])
        descriptor.fetchLimit = limit
        return try context.fetch(descriptor).map(PracticeWord.init)
    }

    /// The language's new words from `startLevel` up, lowest level first (a word beyond the list after the highest
    /// level), then most seen, then oldest. `entered` new words have entered before this call: whenever the count
    /// of new words entered reaches a 5th, that word comes from below `startLevel` (lowest first) while any waits.
    /// `themes` (chosen theme names) share the new words evenly with the level order, one word each in turn, each in the same order; `themesOf` is
    /// the language's batch lookup. Below words fill in when none is left at or above. `levels` is the language's batch lookup. The sort needs
    /// it, so it runs here in memory over a light fetch (text, sighting count, created date). Only the chosen
    /// entries are then loaded in full.
    func newWords(language: String, native: String, limit: Int, startLevel: Int = 1, entered: Int = 0,
                  themes: [String] = [], themesOf: @Sendable ([String]) -> [String: [String]] = { _ in [:] },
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
        let ordered = keys.sorted { ($0.rank, $0.seen, $0.created) < ($1.rank, $1.seen, $1.created) }
        // Sources take turns, one word each: the level order, then each chosen theme. Each source orders its own words
        // the same way (from `startLevel` up, below words apart). A source with none waiting passes; a word taken by
        // one is skipped by the others.
        let themeOf = themes.isEmpty ? [:] : themesOf(texts)
        let sourceWords = [ordered] + themes.map { name in ordered.filter { themeOf[texts[$0.index]]?.contains(name) == true } }
        let queues = sourceWords.flatMap { [$0.filter { $0.rank < startLevel }, $0.filter { $0.rank >= startLevel }] }   // below, from
        var pos = Array(repeating: 0, count: queues.count)
        var taken = Set<Int>()
        func pop(_ q: Int) -> Int? {
            while pos[q] < queues[q].count {
                defer { pos[q] += 1 }
                let i = queues[q][pos[q]].index
                if taken.insert(i).inserted { return i }
            }
            return nil
        }
        let sources = sourceWords.count
        var turn = entered % sources
        var chosen: [VocabEntry] = []
        while chosen.count < limit {
            var picked: Int?
            for step in 0..<sources {
                let s = (turn + step) % sources
                let preferBelow = (entered + chosen.count) % 5 == 4
                let (first, second) = preferBelow ? (2 * s, 2 * s + 1) : (2 * s + 1, 2 * s)
                let i = pop(first) ?? pop(second)
                if let i { picked = i; turn = (s + 1) % sources; break }
            }
            guard let picked else { break }
            chosen.append(candidates[picked])
        }
        var words: [PracticeWord] = []
        for candidate in chosen {
            if let full = try entry(candidate.persistentModelID, in: context) { words.append(PracticeWord(full)) }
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
        return (try? entry(id, in: context)).flatMap { $0 }.map(PracticeWord.init)
    }

    func word(text: String, language: String, native: String) throws -> PracticeWord? {
        noteThread()
        return try ModelContext(modelContainer).wordEntry(for: text, language: language, native: native).map(PracticeWord.init)
    }

    func record(_ input: PracticeAnswerInput) throws -> AnswerOutcome {
        noteThread()
        let context = ModelContext(modelContainer)
        guard let id = input.word.entryID, let entry = try entry(id, in: context) else {
            throw PracticeError.wordGone
        }
        let before = entry.familiarity
        var pendingEntered: StartLevel?
        if input.updatesMemory {
            var state = entry.memory
            // A word with no schedule yet starts its run from the level it was given.
            if state.stability == nil { state.run = Scheduler.startingRun(of: entry.familiarity) }
            state = Scheduler.answer(state, correct: input.correct, at: input.at)
            entry.memory = state
            entry.familiarity = Scheduler.familiarity(forRun: state.run)
            entry.learningStatus = .learning
            if entry.introducedAt == nil {
                entry.introducedAt = input.at
                pendingEntered = input.startLevel
            }
        } else {
            entry.lastAnsweredAt = input.at
        }
        context.insert(PracticeAnswer(entry: entry, answeredAt: input.at, kind: input.kind, correct: input.correct,
                                      isRepeat: !input.updatesMemory, familiarityAfter: entry.familiarity))
        try context.save()
        pendingEntered?.countEntered()   // after the save: a word that failed to save did not enter
        return AnswerOutcome(before: before, after: entry.familiarity, memory: entry.memory)
    }

    /// How many read cards of this word were answered, not counting a wrong answer's repeat. It is the word's turn in its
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
        guard let id = word.entryID else { throw PracticeError.wordGone }
        return try setFamiliarity(.fullyFamiliar, forIDs: [id], at: now, skippingDeleted: false)[0]
    }

    /// Sets the level of each entry in one fetch and one save and returns what each was, for `restore`. A deleted entry is
    /// skipped, or throws `wordGone` when `skippingDeleted` is false.
    func setFamiliarity(_ level: Familiarity, forIDs ids: [PersistentIdentifier], at now: Date,
                        skippingDeleted: Bool = true) throws -> [MemorySnapshot] {
        noteThread()
        let context = ModelContext(modelContainer)
        let entries = try fetchEntries(ids, in: context, skippingDeleted: skippingDeleted)
        let previous = entries.map(MemorySnapshot.init)
        entries.forEach { $0.apply(level, at: now) }
        try context.save()
        return previous
    }

    /// Puts each snapshot back in one fetch and one save. A deleted entry is skipped, or throws `wordGone` when
    /// `skippingDeleted` is false.
    func restore(_ snapshots: [MemorySnapshot], skippingDeleted: Bool = true) throws {
        noteThread()
        let context = ModelContext(modelContainer)
        let byID = Dictionary(snapshots.map { ($0.entryID, $0) }, uniquingKeysWith: { $1 })
        for entry in try fetchEntries(Array(byID.keys), in: context, skippingDeleted: skippingDeleted) {
            byID[entry.persistentModelID]?.restore(to: entry)
        }
        try context.save()
    }

    private func fetchEntries(_ ids: [PersistentIdentifier], in context: ModelContext, skippingDeleted: Bool) throws -> [VocabEntry] {
        let found = try context.fetch(FetchDescriptor<VocabEntry>(predicate: #Predicate { ids.contains($0.persistentModelID) }))
        if !skippingDeleted && found.count < Set(ids).count { throw PracticeError.wordGone }
        return found
    }

    /// The sentence for a read card: the word's good sentences from its newest sightings (a latency cap), the one at
    /// its turn in the rotation (research R9), else one from the bundled corpus. Nil if it has none. The sightings are found through the word's
    /// text, language and native language, because a predicate on the entry's id returns only some of them.
    func passage(for id: PersistentIdentifier, language: any LearningLanguage,
                 excluding removed: Set<UUID> = [], hiding hidden: Set<String> = []) throws -> PracticePassage? {
        noteThread()
        let context = ModelContext(modelContainer)
        guard let entry = try entry(id, in: context) else { return nil }
        let good = try goodSentences(of: entry, in: context, language: language).filter { !removed.contains($0.sightingID) && !hidden.contains($0.text) }
        if !good.isEmpty {
            let chosen = good[try readAnswerCount(for: id) % good.count]
            guard let sighting = chosen.wholeSighting else { return PracticePassage(text: chosen.text, translation: nil, cropJPEG: nil, sightingID: chosen.sightingID) }
            // Fetch only the shown sentence's crop, not the examined sightings' crops.
            let sightingID = sighting.id
            var crop = FetchDescriptor<Occasion>(predicate: #Predicate { $0.id == sightingID })
            crop.fetchLimit = 1
            return PracticePassage(text: chosen.text, translation: sighting.translation,
                                   cropJPEG: try context.fetch(crop).first?.cropJPEG, sightingID: chosen.sightingID)
        }
        // No good sentence of its own: take the bundled corpus's, by the same rotation (research R10).
        let bank = language.exampleSentences(containing: entry.text, limit: Self.bankSentencesRotated).filter { !hidden.contains($0) }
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
        return ReportSighting(occasion)
    }

    /// The word's good sentences from its newest sightings (a latency cap), best first. This never fetches the sightings' crop images.
    /// A read card fetches the one it shows (`passage`). A hint shows the sentence alone.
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
        return ReadSentenceChooser(language: language).goodSentences(holding: word, in: sightings)
    }

    /// The sentences a hint can show for `word` (Story 9): its own good sentences and the bank's together, each once.
    /// A word that is not in the list (a common-word fill) has the bank's only.
    func hintSentences(for word: PracticeWord, language: any LearningLanguage) throws -> [HintSentence] {
        noteThread()
        var found: [HintSentence] = []
        if let id = word.entryID {
            let context = ModelContext(modelContainer)
            if let entry = try entry(id, in: context) {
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

    /// How many of the bank's best sentences for a word the rotation uses.
    static let bankSentencesRotated = 10

    /// How many of a word's newest sightings a read card examines.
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
    /// The word was deleted while the session ran.
    case wordGone
}

extension VocabEntry {
    /// Sets familiarity by hand or by "I know this". The run and the schedule restart from the level (research R2).
    func apply(_ level: Familiarity, at now: Date) {
        memory = Scheduler.settingFamiliarity(level, from: memory, at: now)
        familiarity = level
    }
}

/// Re-reading practice (021).
extension StoreWorker {
    static let rereadMinAge: TimeInterval = 7 * 86_400
    static let rereadRest: TimeInterval = 30 * 86_400

    /// Up to `limit` sightings at least a week old, not re-read in 30 days, of at least three words and holding at
    /// least one due word, most due words first (oldest first among equals). One query of the due words, then each
    /// one's sightings, so the work grows with the due words, not with the sightings.
    func rereadPassages(language: String, native: String, now: Date, limit: Int) throws -> [RereadPassage] {
        noteThread()
        let context = ModelContext(modelContainer)
        let due = try context.fetch(FetchDescriptor<VocabEntry>(predicate: Self.duePredicate(language: language, native: native, now: now)))
        let (oldest, restUntil) = (now.addingTimeInterval(-Self.rereadMinAge), now.addingTimeInterval(-Self.rereadRest))
        var dueCounts: [UUID: (occasion: Occasion, due: Int)] = [:]
        for entry in due {
            for occasion in entry.occasions where occasion.capturedAt <= oldest && (occasion.rereadAt ?? .distantPast) <= restUntil {
                dueCounts[occasion.id, default: (occasion, 0)].due += 1
            }
        }
        let picked = dueCounts.values.filter { $0.occasion.entries.count >= 3 }
            .sorted { ($1.due, $0.occasion.capturedAt) < ($0.due, $1.occasion.capturedAt) }.prefix(limit)
        return picked.map { found in
            RereadPassage(id: found.occasion.id, text: found.occasion.text, words: found.occasion.entries.map {
                RereadWord(word: PracticeWord($0), isDue: $0.isDue(now: now))
            })
        }
    }

    /// Marks the sighting as re-read. Nothing happens if it was deleted.
    func markReread(_ id: UUID, at now: Date) throws {
        noteThread()
        let context = ModelContext(modelContainer)
        var descriptor = FetchDescriptor<Occasion>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        guard let occasion = try context.fetch(descriptor).first else { return }
        occasion.rereadAt = now
        try context.save()
    }
}


extension VocabEntry {
    /// Swift twin of `StoreWorker.duePredicate`, for entries already fetched.
    func isDue(now: Date) -> Bool { familiarity != .fullyFamiliar && (dueAt ?? .distantFuture) <= now }
}
