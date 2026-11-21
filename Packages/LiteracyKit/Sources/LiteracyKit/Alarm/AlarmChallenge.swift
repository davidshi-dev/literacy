import Foundation
import Observation

/// What the challenge still needs and how hard its cards are (012-alarm-practice, research R3). Pure, so the
/// random-answerer measurement can run it a thousand times.
struct ChallengeProgress: Equatable {
    static let baseCount = 5
    /// Cards one snooze or system Stop adds.
    static let cardsPerSnooze = 5
    static let wrongInARowForEasier = 3
    static let lastStep = 3

    private(set) var needed = baseCount
    private(set) var step = 0
    private(set) var wrongInARow = 0

    var isMet: Bool { needed == 0 }

    mutating func addSnoozeCards() { needed += Self.cardsPerSnooze }

    /// Picks up a challenge that was interrupted with `needed` cards left.
    mutating func resume(needed: Int) { self.needed = needed }

    /// Counts one answer; true when it moved the difficulty one step easier.
    @discardableResult
    mutating func record(correct: Bool) -> Bool {
        guard !isMet else { return false }
        if correct {
            needed -= 1
            wrongInARow = 0
            return false
        }
        wrongInARow += 1
        guard wrongInARow == Self.wrongInARowForEasier else { return false }
        wrongInARow = 0
        guard step < Self.lastStep else { return false }
        step += 1
        return true
    }
}

/// The cards that stop a ringing alarm: 5 answered right, 5 more per snooze (the system Stop is one). It runs word-practice sessions
/// of checked cards only (write the reading, choose the meaning) and, after 3 wrong answers in a row, asks
/// easier ones. A right answer resets the count and keeps the step. Answers are recorded by the session.
@MainActor
@Observable
public final class AlarmChallenge {
    /// Cards asked per session; a new one starts when it runs out before the challenge is met.
    static let sessionLength = 10

    public private(set) var session: PracticeSession
    public private(set) var answered = 0
    public private(set) var right = 0
    public private(set) var snoozes = 0
    /// Cards snoozing and stopping added.
    public var added: Int { snoozes * ChallengeProgress.cardsPerSnooze }
    /// Milliseconds from `start()` to the first card being ready; the debug timings line shows it (target: under 1000).
    public private(set) var firstCardMs: Int?
    /// Told after every answer with whether it was right.
    @ObservationIgnored public var onAnswer: (@MainActor (Bool) async -> Void)?

    private var progress = ChallengeProgress()
    private var sessionStep = 0
    @ObservationIgnored private var starting: Task<Void, Never>?
    private let store: VocabularyStore
    private let errors: ErrorReporter
    private let gate: Gate?
    private let startLevel: StartLevel?
    private let makeSession: @MainActor (SessionConfiguration) -> PracticeSession

    public init(store: VocabularyStore, language: any LearningLanguage, errors: ErrorReporter,
                native: String = VocabularyStore.defaultNative,
                clock: any WallClock = SystemWallClock(), gate: Gate? = nil,
                shuffle: @escaping @Sendable ([String]) -> [String] = { $0.shuffled() },
                hidden: HiddenSentences? = nil, startLevel: StartLevel? = nil) {
        self.store = store
        self.errors = errors
        self.gate = gate
        self.startLevel = startLevel
        let make: @MainActor (SessionConfiguration) -> PracticeSession = {
            PracticeSession(configuration: $0, store: store, language: language, errors: errors, native: native, clock: clock, shuffle: shuffle,
                            hidden: hidden, startLevel: startLevel)
        }
        makeSession = make
        session = make(Self.configuration(step: 0))
    }

    /// Right answers still needed.
    public var needed: Int { progress.needed }
    public var isMet: Bool { progress.isMet }
    /// 0 is the full challenge; each step is easier (1 choose-meaning only, 2 best-known words first, 3 two meanings).
    public var step: Int { progress.step }

    /// The cards of one difficulty step: checked kinds only, filled from common words when the list is short.
    static func configuration(step: Int) -> SessionConfiguration {
        SessionConfiguration(length: sessionLength, kinds: step == 0 ? [.writeReading, .chooseMeaning, .fillGap] : [.chooseMeaning],
                             meanings: step >= 3 ? 2 : 4, order: step >= 2 ? .bestKnownFirst : .mostDue,
                             fillFromCommonWords: true, newPerDay: sessionLength, beyondDailyLimit: true)
    }

    /// Starts the first session once: a ring, a launch and the scene becoming active can all ask for it, and a
    /// second ask waits for the first instead of choosing the cards again (which would swap the first card).
    public func start() async {
        let starting = starting ?? Task { @MainActor in
            let began = ContinuousClock.now
            await savePendingGateAnswers()
            await session.start()
            firstCardMs = (ContinuousClock.now - began).milliseconds
        }
        self.starting = starting
        await starting.value
    }

    /// Answers given on the blocking screen count as practice before the cards are chosen, so the gate and the
    /// alarm share one question queue (016 Story 2). Runs off the main actor.
    private func savePendingGateAnswers() async {
        guard let gate else { return }
        let store = store, errors = errors, startLevel = startLevel
        await Task.detached { await gate.recordPractice(in: store, errors: errors, startLevel: startLevel) }.value
    }

    /// Continues a challenge the process lost: `needed` cards are still due, snoozes included; `snoozes` of them
    /// were added by snoozing or stopping.
    public func resume(needed: Int, snoozes: Int) {
        progress.resume(needed: needed)
        self.snoozes = snoozes
    }

    // MARK: Answering (each records through the session)

    public func submit(reading typed: String) async { await counting { await $0.submit(reading: typed) } }

    public func submit(gap typed: String) async { await counting { await $0.submit(gap: typed) } }

    public func dontKnow() async { await counting { await $0.dontKnow() } }

    public func choose(_ meaning: String) async { await counting { await $0.choose(meaning) } }

    /// Snooze: 5 more cards.
    public func snooze() {
        progress.addSnoozeCards()
        snoozes += 1
    }

    /// Moves on from an answered card: the next card, from a new session when the difficulty changed or the
    /// last one ran out.
    public func advance() async {
        guard !isMet else { return session.leave() }
        if progress.step == sessionStep, session.state == .asking { await session.advance() }
        guard progress.step != sessionStep || session.state == .finished else { return }
        session.leave()
        sessionStep = progress.step
        session = makeSession(Self.configuration(step: sessionStep))
        await session.start()
    }

    /// Runs one answer on the session, then counts it if the session took it.
    private func counting(_ answer: (PracticeSession) async -> Void) async {
        let before = session.answers.count
        await answer(session)
        guard session.answers.count > before, let given = session.answers.last else { return }
        let correct = given.correct
        if let gate {
            let word = given.card.word.text
            await Task.detached { gate.removeCards(for: word) }.value
        }
        answered += 1
        if correct { right += 1 }
        progress.record(correct: correct)
        await onAnswer?(correct)
    }
}
