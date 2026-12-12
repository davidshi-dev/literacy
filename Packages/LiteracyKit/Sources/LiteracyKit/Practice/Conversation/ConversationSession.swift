import Foundation
import Observation

/// 013 Story 1: a short talk with a tutor that uses the user's due words. The model writes the lines and judges the
/// answers. Judgements are held here and written as practice answers by `saveAnswers()` when the summary closes.
@MainActor
@Observable
public final class ConversationSession {
    public static let maxWords = 10

    public struct Line: Equatable, Sendable { public let fromTutor: Bool; public let text: String }
    public enum Command: Equatable, Sendable { case slower, showText, end, addWord(String) }
    public struct Done: Equatable, Identifiable, Sendable { public let id = UUID(); public let command: Command }

    public private(set) var lines: [Line] = []
    /// The words the tutor works in, in the order chosen.
    public private(set) var words: [PracticeWord] = []
    /// Latest judgement per word, in the order first judged. The summary flips these.
    public private(set) var judgements: [(word: String, right: Bool)] = []
    public private(set) var done: [Done] = []
    /// New words of the tutor's last line, offered after "add this" with no word named.
    public private(set) var offered: [String] = []
    /// Words the tutor used that are not in To Learn, each with the first sentence it was used in. The summary offers them.
    public private(set) var newWords: [(word: String, sentence: String)] = []
    /// The talk is over (End, "end" or Done) and the summary shows: a turn still in flight is dropped.
    public private(set) var finished = false
    public private(set) var slower = false
    /// How fast the tutor's voice goes, as a multiple of normal: slower once "slower" is on, normal again after undo.
    public var speechRate: Float { slower ? 0.6 : 1 }
    public private(set) var textShown = false
    /// The last Add from the summary or an offer failed.
    public private(set) var addFailed = false
    public private(set) var repeatPhrase: String?
    /// The model could not answer; what is on screen stays.
    public private(set) var failed = false
    /// Target length in minutes (fixed), and when the talk began. Reaching the target does not end the talk.
    public let targetMinutes = 5
    public private(set) var startedAt: Date?
    public private(set) var topic: String?
    public private(set) var busy = false
    /// The microphone is open.
    public private(set) var listening = false

    private let model: any TutorModel
    private let store: VocabularyStore
    private let language: any LearningLanguage
    private let native: String
    private let errors: ErrorReporter
    private let clock: any WallClock
    private var added: [UUID: String] = [:]
    private var level = TutorLevel.beginner
    private var offeredSentence: String?
    private var endings = 0   // counts End taps: a call that began before one drops its result
    private var listenTask: Task<String?, Never>?

    public init(model: any TutorModel, store: VocabularyStore, language: any LearningLanguage, errors: ErrorReporter,
                native: String = VocabularyStore.defaultNative, clock: any WallClock = SystemWallClock()) {
        self.model = model; self.store = store; self.language = language
        self.errors = errors; self.native = native; self.clock = clock
    }

    /// Elapsed time as a share of the target, 0...1.
    public func progress(at now: Date) -> Double {
        guard let startedAt else { return 0 }
        return min(1, max(0, now.timeIntervalSince(startedAt) / Double(targetMinutes * 60)))
    }

    /// Chooses the words and gets the tutor's first line. An empty `topic` lets the tutor choose, or is the `focus` word when there is one.
    /// `focus` (a word from the word sheet) is always among the words, first.
    public func start(topic: String? = nil, focus: String? = nil) async {
        let trimmed = topic?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.topic = trimmed?.isEmpty == false ? trimmed : focus
        startedAt = clock.now
        let id = language.id
        var chosen = (try? await store.dueWords(language: id, native: native, limit: Self.maxWords, now: clock.now)) ?? []
        if let focus, let word = try? await store.word(text: focus, language: id, native: native) {
            chosen = Array(([word] + chosen.filter { $0.text != focus }).prefix(Self.maxWords))
        }
        let missing = Self.maxWords - chosen.count
        if missing > 0 {
            let language = language, taken = Set(chosen.map(\.text))
            let common = await Task.detached { language.commonWords(limit: missing, excluding: taken) }.value
            chosen += common.map { PracticeWord(entryID: nil, text: $0.text, readings: $0.readings) }
        }
        words = chosen
        level = Self.level(of: chosen)
        await ask(nil)
    }

    static func level(of words: [PracticeWord]) -> TutorLevel {
        let known = words.filter { $0.entryID != nil }
        guard !known.isEmpty else { return .beginner }
        let mean = Double(known.map(\.familiarity.rawValue).reduce(0, +)) / Double(known.count)
        return mean < 2.5 ? .beginner : mean < 4 ? .intermediate : .advanced
    }

    /// The user's turn, spoken or typed. Ignored while the tutor is answering (one model session, one turn at a time).
    public func send(_ text: String) async {
        guard !finished, !busy else { return }
        listenTask?.cancel()   // typing always works: it closes an open microphone
        listenTask = nil
        lines.append(Line(fromTutor: false, text: text))
        await ask(text)
    }

    /// One turn of talking: `speak` says the tutor's last line and returns when it stops; then the microphone opens
    /// and closes when the user pauses, and what was said is sent. Typing (`send`) closes it first and wins; a
    /// listener that cannot listen leaves typing only.
    public func takeTurn(speak: (String) async -> Void, listener: any SpeechListening) async {
        guard !finished, let line = lines.last, line.fromTutor else { return }
        await speak(line.text)
        guard !Task.isCancelled else { return }
        let speech = language.speechLanguage
        let task = Task.detached { try? await listener.listen(language: speech) }
        listenTask = task
        listening = true
        let said = await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
        listening = false
        let typedOver = listenTask != task
        listenTask = nil
        guard !typedOver, !Task.isCancelled, let said, !said.isEmpty else { return }
        await send(said)
    }

    private func ask(_ userSaid: String?) async {
        busy = true
        defer { busy = false }
        let request = TutorRequest(userSaid: userSaid, words: words.map(\.text), level: level, topic: topic)
        let model = model, epoch = endings
        do {
            let turn = try await Task.detached { try await model.turn(request) }.value
            guard epoch == endings else { return }
            failed = false
            await apply(turn)
        } catch is CancellationError {
        } catch {
            failed = true
            errors.record(error, stage: "conversationTurn")
        }
    }

    private func apply(_ turn: TutorTurn) async {
        guard !finished else { return }
        let fresh = await unlisted(in: turn.line)
        guard !finished else { return }   // the talk may have ended during the lookup
        let offerFrom = lines.last(where: \.fromTutor)?.text   // the line the user just heard, before the new one
        lines.append(Line(fromTutor: true, text: turn.line))
        for word in fresh where !newWords.contains(where: { $0.word == word }) { newWords.append((word, turn.line)) }
        repeatPhrase = turn.repeatPhrase
        let due = Set(words.map(\.text))
        for j in turn.judgements where due.contains(j.word) { setJudgement(j.word, j.right) }
        switch turn.userTurn {
        case .reply: break
        case .slower: run(.slower)
        case .showText: run(.showText)
        case .end: run(.end)
        case .addThis:
            guard let sentence = offerFrom else { break }
            if let named = turn.addWord, !named.isEmpty { await add(named, in: sentence) } else { await offer(from: sentence) }
        }
    }

    /// A control's button: does what the spoken command does, and shows as done with undo.
    public func run(_ command: Command) {
        switch command {
        case .slower: slower = true
        case .showText: textShown = true
        case .end: finish(); return   // one way to end: the summary shows, and "Keep talking" is its undo
        case .addWord: return   // adding goes through `add`
        }
        done.append(Done(command: command))
    }

    private func setJudgement(_ word: String, _ right: Bool) {
        if let i = judgements.firstIndex(where: { $0.word == word }) { judgements[i].right = right } else { judgements.append((word, right)) }
    }

    /// The summary's flip.
    public func flip(_ word: String) {
        if let i = judgements.firstIndex(where: { $0.word == word }) { judgements[i].right.toggle() }
    }

    /// The words of `sentence` that are not in To Learn, in order.
    private func unlisted(in sentence: String) async -> [String] {
        let texts = language.segmenter.words(in: sentence).map(\.text)
        let seen = (try? await store.offMain { [language = language.id, native, words = Set(texts)] in
            try await $0.listed(among: words, language: language, native: native)
        }) ?? []
        return texts.filter { !seen.contains($0) }
    }

    private func offer(from sentence: String) async {
        offeredSentence = sentence
        offered = await unlisted(in: sentence)
    }

    /// End: the talk stops. A turn in flight or a listening microphone is dropped so nothing lands behind the summary.
    public func finish() {
        finished = true
        endings += 1
        listenTask?.cancel()
    }

    /// The summary's undo: back to the talk. A turn dropped by `finish` is asked again.
    public func resume() async {
        finished = false
        if let last = lines.last, !last.fromTutor { await ask(last.text) }
    }

    /// Adds `word` with the tutor's sentence as its sighting (constitution 5.5.0). Shown as done, with undo.
    public func add(_ word: String, in sentence: String? = nil) async {
        guard let sentence = sentence ?? offeredSentence ?? lines.last(where: \.fromTutor)?.text else { return }
        let token = language.segmenter.words(in: sentence).first { $0.text == word } ?? language.segmenter.tokens([word]).first
        guard let token else { return }
        let id = UUID()
        do {
            try await store.collect([NewOccasion(id: id, text: sentence, reading: nil, cropJPEG: nil, origin: .conversation,
                                                 capturedAt: clock.now, words: [token])], language: language, native: native)
            added[id] = word
            offered.removeAll { $0 == word }
            newWords.removeAll { $0.word == word }
            addFailed = false
            done.append(Done(command: .addWord(word)))
        } catch { addFailed = true; errors.record(error, stage: "conversationAdd") }
    }

    /// Reverses one shown command.
    public func undo(_ item: Done) async {
        guard let i = done.firstIndex(of: item) else { return }
        switch item.command {
        case .slower: slower = false
        case .showText: textShown = false
        case .end: return
        case .addWord(let word):
            if let id = added.first(where: { $0.value == word })?.key {
                do { try await store.removeOccasionInBackground(id) } catch { errors.record(error, stage: "conversationUndoAdd"); return }
                added[id] = nil
            }
        }
        done.remove(at: i)
    }

    /// Writes the held judgements as practice answers (when the summary closes), once. Words that are not stored
    /// (the beginner fallback) have no entry to answer.
    public func saveAnswers() async {
        let at = clock.now, kept = judgements
        judgements = []
        for j in kept {
            guard let word = words.first(where: { $0.text == j.word }), word.entryID != nil else { continue }
            do {
                _ = try await store.record(PracticeAnswerInput(word: word, kind: .read, correct: j.right, at: at, startLevel: nil))
            } catch { errors.record(error, stage: "conversationAnswer") }
        }
    }
}
