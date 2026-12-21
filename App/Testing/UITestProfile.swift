#if DEBUG
import CoreGraphics
import Foundation
import LiteracyKit
import os

/// What the simulator can't provide, replaced for UI tests, chosen by launch arguments (DEBUG builds only):
///
/// - `-uitest-translator installed | missing | failing`: translations come from `FakeTranslator` instead of
///   Apple Translation (not available on the simulator). `missing` behaves like a language pack that is not
///   downloaded; `failing` like an engine that errors.
/// - `-uitest-voice present | absent`: speech comes from `FakeSynthesizer`, with or without a Chinese voice.
///
/// - `-uitest-catalog on`: the language picker offers English, French, German, Spanish and Japanese, each
///   installed (the simulator reports no translation languages).
///
/// - `-uitest-fresh-setup`: only a marker for the UI tests: they do not pass `-setupComplete YES` with it, so the first-run screen shows.
///
/// - `-uitest-no-collect`: collection is skipped, so a flow can time the view on its own.
/// - `-uitest-collect-delay <ms>`: collection starts that long after the passages are shown.
/// - `-uitest-seed <n>`: an empty To Learn list is filled with n words, each with a sighting, before the first screen.
/// - `-uitest-seed-progress YES`: the list is replaced by a year of dated sightings plus this week's answers, so the
///   progress screen's numbers are known: 1 new word, 1 moved up, 50% right, 2 cards answered, 3 words met (020).
/// - `-uitest-seed-sentence YES`: the list is replaced by one word (天气) met in a two-sentence sighting whose first
///   sentence is a good example, so a read card shows one sentence and its translation (011 Story 2). `PAIR` also adds
///   公园 to the same sighting (008 Story 2: picking several words in a word report).
/// - `-uitest-talk` with `-uitest-seed-sentence` makes 天气 due, so the talk practises it.
/// - `-uitest-seed-level <n>`: with `-uitest-seed-sentence`, 天气 is at familiarity n (2 or more asks sentence cards) and its sighting
///   is the one good sentence alone, translated, so every sentence card can be built (011 Story 10).
/// - `-uitest-commenter available | slow | unavailable-<reason> | failing`: the comment on a sentence the user wrote comes from
///   `UITestSentenceCommenter` instead of the phone's language model (not on the simulator). `available` answers at once; `slow`
///   after `-uitest-comment-delay <ms>` (1500 by default), so the card's "checking" state and grading before the comment can be
///   seen; `unavailable-<reason>` (`deviceNotEligible`, `notEnabled`, `notReady`, `languageUnsupported`) is a phone with no model;
///   `failing` is a model that gives no comment. A sentence holding the word is judged right, any other not. With `-uitest-probes`
///   the card carries a one-point `comment-ms` element whose value is the milliseconds from submitting to the comment.
/// - `-uitest-talk spoken | typed | refused`: the conversation's tutor is `FakeTutorModel` (opening line, a reply, a show-text command, a
///   slower command, then replies) and the microphone is `FakeSpeechListener`: `spoken` hears 我很好 then "show text";
///   `typed` hears nothing; `refused` is typed with the microphone refused. The tutor's lines are not spoken aloud (the stand-in synthesizer takes 20 s), and no permission is asked (013).
/// - `-uitest-hook passing | failcheck`: the character hook's text generator is `UITestTextGenerator`
///   instead of the phone's language model (022). `passing` names every part with a listed meaning, so the check passes;
///   `failcheck` writes a hook that names no part (both tries fail). With `-uitest-hook-delay <ms>` the model answers after that time; with `-uitest-hook-hold <path>` it answers once
///   a file exists at that path (the flow creates it; the wait is bounded at 60 s).
/// - `-uitest-word-seed YES`: the list is emptied and the word schedule holds three words shown in the last three hours,
///   not yet collected (天气 with an example sentence, 朋友, 学习); every `-uitest-` launch starts from no schedule
///   (017-daily-word).
/// - `-uitest-word-open YES`: with the seed, the app is handed the first seeded word's widget link at launch, as the
///   system hands it when the widget is tapped.
/// - `-uitest-word-widget YES`: the screen is the widget gallery (`WordWidgetGallery`): the word widgets' views, drawn
///   in the app, because the simulator cannot place a widget.
/// - `-uitest-practice-kinds <kind,kind>`: practice asks only those card kinds (`read`, `writeReading`, `chooseMeaning`);
///   without it, every UI-test launch starts with all three (011 Story 9).
/// - `-uitest-reread changes`: the second read changes the first kept passage (its text reversed).
/// - `-uitest-intent translate-screen`: the debug capture (`LITERACY_DEBUG_CAPTURE`) is handed to the
///   Translate Screen intent's `perform`, as the Shortcut does, instead of straight to the router.
/// - `-uitest-pictures first`: the first recognized passage is rejected as picture-like, so it shows as an outline.
/// - `-uitest-fail-after <n>`: with the `installed` translator, the engine errors once it has been asked for n passages.
/// - `-uitest-translation-delay <ms>`: how long the stand-in translator takes for each passage (30 by default), so a
///   flow can act while translations are still arriving.
/// - `-uitest-very-long-translation`: as above with a much longer sentence, so a box also shrinks to the floor and truncates.
/// - `-uitest-camera <path>`: the in-app camera is a stand-in (`FixtureCamera`) that hands over the photo at `<path>`
///   (a JPEG with any orientation tag, a PNG) instead of an `AVCaptureSession`; the preview is blank. Zoom, focus
///   marks, the countdown and the shutter run as on a phone. `-uitest-camera-access denied` makes it report that the
///   owner refused camera access.
/// - `-uitest-intent open-camera`: the Open Camera intent's `perform` runs at launch, as the Shortcut does, and a
///   one-point button `open-camera-intent` (with `-uitest-probes`) runs it again while the app is open.
/// - `-uitest-share-host` (with `-uitest-share-kind image | pdf | text` and `-uitest-share-path`): the app opens the
///   system share sheet on that content so the real share extension runs; the translator and voice choices are
///   copied to the app group's defaults for it to read (`ShareTestHost.swift`).
/// - `-uitest-present <path>`: a one-point button `present-capture` shows that image as a screenshot capture
///   (`DebugTriggers`), so a flow can time the screenshot path from a tap.
/// - `-uitest-card-open <path>`: a one-point button `open-from-card` shows that image as the card's capture and opens it
///   in the overlay as the card's "Open in literacy" does (`DebugTriggers`).
/// - `-uitest-nudge on | refused | tap`: the daily talk reminder is set with `FakeNudgeScheduler` (no system notification);
///   `refused` is a refused permission; `tap` also acts as if the reminder was tapped at launch, so Talk opens.
/// - `-uitest-alarm on | refused | failing | ring | pending | stop`: alarms are set with `FakeAlarmScheduler` instead of
///   AlarmKit; every `-uitest-` launch starts from a clean list; `refused` is a refused permission; `failing` has the system refuse the first alarm it
///   is asked to set (later ones succeed); `ring` also adds an alarm and presses Answer on it at launch, so its
///   challenge is pending; `pending` adds an alarm whose challenge is already pending, as after a ring the app was
///   killed through, and opens the app plainly; `stop` adds an alarm and runs the Stop intent at launch
///   (012-alarm-practice). `unregistered` has the system silently drop the first alarm it is asked to set, and
///   `permission-off` allows setting but reports alarms not allowed (the problem row); both also show the warnings of
///   story 5. A follow-up of 15 s or less (a test ring) rings by itself.
/// - `-uitest-gate on | ask | refused | unlock-failing | refill`: the app gate (016-app-gate-practice) runs on stand-ins: Screen Time permission
///   is `FakeGateAuthorization` (`on` allowed, `ask` not asked yet, `refused` refused the first time; `unlock-failing` is `on` and the first block the blocker is asked to lift stays, as when
///   the phone would not lift it, 016 Story 2); the picker's
///   apps are two fixed ones and the blocker is `RecordingGateBlocker`; the gate's counts, tallies and allowed time start
///   empty and the deck is 30 fixed cards (card i: word `词i`, right meaning `meaning i`; an even card shows it, an odd card shows `other i`), so a flow
///   knows each answer. `refill` starts with no deck and lets the app's real refill fill it from the To Learn list (with `-uitest-seed`). In setup, each gated app has a "Test shield" screen (`GateTestShield`).
/// - `-uitest-keep`: skips the launch reset (`resetAll`); a later launch of a flow that must find what an earlier one left passes it.
/// - `-uitest-no-scene-status-bar`: the scene saves no status-bar height, so a capture uses the one an earlier launch saved.
/// - `-uitest-probes`: one-point elements report the longest main-thread stall, how many passages the stand-in
///   translator was asked for, and what the stand-in synthesizer was asked to say and how often it looked up a
///   voice (`UITestProbes.swift`).
/// - `-uitest-server recording | offline`: telemetry goes to a stand-in server that records each request in
///   `Documents/UITestServer/` or holds it, with a server identity the simulator build otherwise lacks (`UITestServer.swift`).
/// - `-uitest-store unreadable`: the To Learn list can't be opened at launch, until Retry; the file on disk is untouched.
/// - `-uitest-store hidden | restore`: the shared store's files are set aside (nothing is created in their place) or
///   put back; see `setsTheGroupStoreAside`.
///
/// Each stand-in sits behind the same protocol the system implementation does, so the screens, the
/// pipeline and the collection run exactly as on a phone (docs/testing.md).
enum UITestProfile {
    /// Applied once at launch, before the first screen.
    @MainActor static func applyLaunchArguments() {
        resetAll()
        if let identity = serverIdentity { InstallIdentity.main = identity }
        #if !SHARE_EXTENSION
        if isSet(ShareTestHost.launchArgument) { ShareTestHost.shareStandIns() }
        #endif
    }

    /// Where the stand-ins are read: the launch arguments, or in the share extension (which has none) the values the
    /// app copied to the app group's defaults (`ShareTestHost`).
    private static var defaults: UserDefaults {
        #if SHARE_EXTENSION
        AppGroup.defaults
        #else
        .standard
        #endif
    }

    private static func isSet(_ flag: String) -> Bool { ProcessInfo.processInfo.arguments.contains(flag) }

    /// The flags that reset or replace the store, the alarms, the history or the setup state are read only on a
    /// simulator, so a UI test run on the owner's phone (`tools/device_probe.sh`) can't wipe real data.
    private static var mayReplaceRealData: Bool {
        #if targetEnvironment(simulator)
        true
        #else
        false
        #endif
    }

    static var collectionGate: CollectionGate {
        if isSet("-uitest-no-collect") { return .skip }
        let delay = UserDefaults.standard.integer(forKey: "uitest-collect-delay")
        return delay > 0 ? .delay(.milliseconds(delay)) : .open
    }

    /// `-uitest-store hidden`: the shared store's files are renamed with a `.hidden` suffix and the list is not opened
    /// (the app never creates one), so a share can come before the app was ever opened; true when it did so.
    /// `-uitest-store restore` puts them back first.
    @MainActor static func setsTheGroupStoreAside(_ group: URL) throws -> Bool {
        let mode = UserDefaults.standard.string(forKey: "uitest-store")
        guard mayReplaceRealData, mode == "hidden" || mode == "restore" else { return false }
        for suffix in ["", "-shm", "-wal"] {
            let (live, aside) = (URL(fileURLWithPath: group.path + suffix), URL(fileURLWithPath: group.path + suffix + ".hidden"))
            if mode == "hidden", FileManager.default.fileExists(atPath: live.path) { try FileManager.default.moveItem(at: live, to: aside) }
            if mode == "restore", FileManager.default.fileExists(atPath: aside.path) { try FileManager.default.moveItem(at: aside, to: live) }
        }
        return mode == "hidden"
    }

    static var seedCount: Int { mayReplaceRealData ? UserDefaults.standard.integer(forKey: "uitest-seed") : 0 }

    static var seedSentence: Bool { mayReplaceRealData && ["YES", "PAIR", "TRIO"].contains(UserDefaults.standard.string(forKey: "uitest-seed-sentence")) }

    /// `-uitest-seed-level <n>`: see the list above.
    static var seedLevel: Familiarity {
        Familiarity(rawValue: UserDefaults.standard.integer(forKey: "uitest-seed-level")) ?? .unfamiliar
    }


    /// `-uitest-hook`: see the list above.
    static var textGenerator: UITestTextGenerator? {
        guard mayReplaceRealData, let mode = UserDefaults.standard.string(forKey: "uitest-hook") else { return nil }
        return UITestTextGenerator(mode: mode, delay: .milliseconds(UserDefaults.standard.integer(forKey: "uitest-hook-delay")),
                                    holdUntilFile: UserDefaults.standard.string(forKey: "uitest-hook-hold"))
    }

    /// `-uitest-talk refused`: the microphone permission is refused (the listener is then `RefusedSpeechListener`).
    static var talkMicRefused: Bool { talk != nil && UserDefaults.standard.string(forKey: "uitest-talk") == "refused" }

    /// `-uitest-talk`: see the list above.
    static var talk: (model: any TutorModel, listener: any SpeechListening)? {
        guard mayReplaceRealData, let mode = UserDefaults.standard.string(forKey: "uitest-talk") else { return nil }
        let model = FakeTutorModel([
            TutorTurn(line: "你好!今天天气怎么样?"),
            TutorTurn(line: "很好!你想喝水吗?", judgements: [Judgement(word: "天气", right: true)]),
            TutorTurn(line: "好的。", userTurn: .showText),
            TutorTurn(line: "慢一点。", userTurn: .slower),
            TutorTurn(line: "再见!")])
        return (model, FakeSpeechListener(mode == "spoken" ? ["我很好", "show text"] : []))
    }

    /// `-uitest-commenter`: see the list above.
    static var commenter: UITestSentenceCommenter? {
        guard mayReplaceRealData, let mode = UserDefaults.standard.string(forKey: "uitest-commenter") else { return nil }
        let delay = UserDefaults.standard.object(forKey: "uitest-comment-delay") == nil ? 1500
            : UserDefaults.standard.integer(forKey: "uitest-comment-delay")
        return UITestSentenceCommenter(mode: mode, delay: .milliseconds(delay))
    }

    /// `-uitest-seed-sentence PAIR` adds a second word (公园) to the same sighting, so a word report has a word to pick.
    /// `TRIO` adds 学校 too (HSK 1, in the school theme), so a theme has a word to bring forward (024 Story 4).
    static var seedSentenceNeighbours: [String] {
        switch UserDefaults.standard.string(forKey: "uitest-seed-sentence") {
        case "PAIR": ["公园"]
        case "TRIO": ["公园", "学校"]
        default: []
        }
    }

    /// `-uitest-word-seed YES` plans three words that are due and not yet collected, and empties the list so they are all it holds.
    @MainActor static func seedWordSchedule(store: VocabularyStore, language: any LearningLanguage, native: String) {
        guard mayReplaceRealData, UserDefaults.standard.bool(forKey: "uitest-word-seed") else { return }
        let file = WordScheduleFile.shared
        try? store.seed(0, language: language.id, native: native, replacing: true)
        let words = [("天气", "tiān qì", "test weather", "今天天气很好。"), ("朋友", "péng you", "test friend", nil),
                     ("学习", "xué xí", "test study", nil)]
        let now = Date.now
        try? file.update { schedule in
            var pair = PairSchedule()
            for (index, word) in words.enumerated() {
                pair.plan(ScheduledWord(id: UUID(), date: now.addingTimeInterval(Double(index - 3) * 3600), word: word.0,
                                        reading: word.1, meaning: word.2, sentence: word.3, collected: false))
            }
            schedule.pairs[WordSchedule.key(language: language.id, native: native)] = pair
        }
    }

    /// The launch's seeding: practice kinds always, and the list, word schedule and sentence when `store` is open.
    @MainActor static func seed(store: VocabularyStore?, languages: LanguageSettings, practice: PracticePreferences) {
        setPracticeKinds(practice)
        guard let store else { return }
        let (language, native) = (languages.language, languages.native.minimalIdentifier)
        if seedCount > 0 { try? store.seed(seedCount, language: language.id, native: native, replacing: false) }
        seedWordSchedule(store: store, language: language, native: native)
        if mayReplaceRealData, UserDefaults.standard.bool(forKey: "uitest-seed-progress") {
            try? store.seedProgress(language: language.id, native: native)
        }
        if seedSentence {
            try? store.seedSentence(language: language.id, native: native, alsoWords: seedSentenceNeighbours, familiarity: seedLevel,
                                      due: UserDefaults.standard.string(forKey: "uitest-talk") != nil)
        }
    }

    /// `-uitest-word-open YES`: the first seeded word's link; nil without the flag.
    static func wordLinkToOpen(language: String, native: String) -> URL? {
        guard mayReplaceRealData, UserDefaults.standard.bool(forKey: "uitest-word-open") else { return nil }
        return WordLink(language: language, native: native, text: "天气").url
    }

    /// `-uitest-word-widget YES`: see the list above.
    static var wordWidgetGallery: Bool { mayReplaceRealData && UserDefaults.standard.bool(forKey: "uitest-word-widget") }

    /// The number of passages after which the stand-in engine fails; nil = never.
    static var failAfter: Int? {
        UserDefaults.standard.object(forKey: "uitest-fail-after") == nil ? nil : UserDefaults.standard.integer(forKey: "uitest-fail-after")
    }

    /// `-uitest-alarm`: see the list above.
    private static var alarmMode: String? { mayReplaceRealData ? UserDefaults.standard.string(forKey: "uitest-alarm") : nil }

    static var alarmScheduler: (any AlarmScheduling)? {
        alarmMode.map {
            FakeAlarmScheduler(allowed: $0 != "refused", refusesFirstSchedule: $0 == "failing",
                               dropsFirstSchedule: $0 == "unregistered", reportsNotAllowed: $0 == "permission-off")
        }
    }

    static var alarmNotifier: (any AlarmNotifying)? { alarmMode.map { FakeAlarmNotifier(allowed: $0 != "permission-off") } }

    /// `-uitest-nudge`: see the list above.
    private static var nudgeMode: String? { mayReplaceRealData ? UserDefaults.standard.string(forKey: "uitest-nudge") : nil }
    static var nudgeScheduler: (any NudgeScheduling)? { nudgeMode.map { FakeNudgeScheduler(allowed: $0 != "refused") } }
    static var nudgeTappedAtLaunch: Bool { nudgeMode == "tap" }

    /// `-uitest-practice-kinds a,b`: the card kinds on; every kind otherwise.
    static func setPracticeKinds(_ preferences: PracticePreferences) {
        guard mayReplaceRealData, let named = UserDefaults.standard.string(forKey: "uitest-practice-kinds") else { return }
        preferences.kinds = Set(named.split(separator: ",").compactMap { CardKind(rawValue: String($0)) })
    }

    enum AlarmLaunch: String { case answer = "ring", pending, stop, missed }

    /// `-uitest-alarm ring | pending | stop | missed` (missed: pending, and a held ring sounded unseen): the alarm that is added at launch and how it reaches the app, else nil.
    static func ringAtLaunch(_ settings: AlarmSettings) -> (id: UUID, how: AlarmLaunch)? {
        guard let how = alarmMode.flatMap(AlarmLaunch.init) else { return nil }
        let alarm = Alarm(hour: 7, minute: 30, label: "Wake up")
        settings.add(alarm)
        if how == .pending || how == .missed { settings.markPending([alarm.id]) }
        if how == .missed { settings.heldRings[alarm.id] = [Date().addingTimeInterval(-60)] }
        return (alarm.id, how)
    }

    /// `-uitest-very-long-translation`: see the list above.
    static var veryLongTranslation: Bool { isSet("-uitest-very-long-translation") }

    /// How long the stand-in translator takes per passage.
    static var translationDelay: Duration {
        .milliseconds(UserDefaults.standard.object(forKey: "uitest-translation-delay") == nil ? 30
                      : UserDefaults.standard.integer(forKey: "uitest-translation-delay"))
    }

    static func recognizing(language: any LearningLanguage) -> ((any TextRecognizing) -> any TextRecognizing)? {
        if UserDefaults.standard.string(forKey: "uitest-pictures") == "first" { return { FirstPassageRejected(base: $0) } }
        guard UserDefaults.standard.string(forKey: "uitest-reread") == "changes" else { return nil }
        return { ChangingRereadRecognizer(base: $0, language: language) }
    }

    static var capturesThroughTheIntent: Bool {
        UserDefaults.standard.string(forKey: "uitest-intent") == "translate-screen"
    }

    /// `-uitest-present <path>`: see `DebugTriggers`.
    static var presentPath: String? { UserDefaults.standard.string(forKey: "uitest-present") }

    /// `-uitest-card-open <path>`: see `DebugTriggers`.
    static var cardOpenPath: String? { UserDefaults.standard.string(forKey: "uitest-card-open") }

    static var opensTheCameraThroughTheIntent: Bool {
        UserDefaults.standard.string(forKey: "uitest-intent") == "open-camera"
    }

    #if !SHARE_EXTENSION
    @MainActor static var camera: (any CameraStandIn)? {
        UserDefaults.standard.string(forKey: "uitest-camera").map {
            FixtureCamera(path: $0, allowed: UserDefaults.standard.string(forKey: "uitest-camera-access") != "denied")
        }
    }
    #endif

    /// True once: the first opening of the list fails, Retry succeeds.
    @MainActor static var storeFailsOnce: Bool {
        guard UserDefaults.standard.string(forKey: "uitest-store") == "unreadable", !storeFailed else { return false }
        storeFailed = true
        return true
    }
    @MainActor private static var storeFailed = false

    static var textTranslator: (any TextTranslating)? {
        defaults.string(forKey: "uitest-translator").flatMap(FakeTranslator.Mode.init(rawValue:)).map(FakeTextTranslator.init)
    }

    static var translator: PassageTranslating? {
        defaults.string(forKey: "uitest-translator").flatMap(FakeTranslator.Mode.init(rawValue:))
            .map(FakeTranslator.init)
    }

    /// What setup's language-pack step finds, following `-uitest-translator`: installed → working, missing → missing,
    /// failing → downloaded but broken. Nil when no stand-in translator is chosen.
    static func packCheck(sample: String) -> PackCheck? {
        guard let mode = defaults.string(forKey: "uitest-translator").flatMap(FakeTranslator.Mode.init(rawValue:))
        else { return nil }
        switch mode {
        case .installed: return .working(sample: sample, translation: "EN: \(sample)")
        case .missing: return .missing
        case .failing: return .broken("The UI tests' translator fails.")
        }
    }

    static var catalog: (any TranslationCatalog)? {
        UserDefaults.standard.string(forKey: "uitest-catalog") == nil ? nil : FakeCatalog()
    }

    @MainActor static var synthesizer: (any SpeechSynthesizing)? {
        defaults.string(forKey: "uitest-voice").map { _ in FakeSynthesizer() }
    }

    /// Whether the stand-in has a voice (`-uitest-voice present|missing`); counts each lookup in `SpeechRecorder`.
    static var hasVoice: (@Sendable (String) -> Bool)? {
        defaults.string(forKey: "uitest-voice").map { setting in
            let voice = setting == "present"
            return { _ in
                Task { @MainActor in SpeechRecorder.voiceLookups += 1 }
                return voice
            }
        }
    }
}

/// Translates a passage to `"EN: <text>"` after a short delay, as the engine streams: the screens see
/// the same sequence of arrivals as with Apple Translation.
struct FakeTranslator: PassageTranslating {
    enum Mode: String { case installed, missing, failing }
    struct Failure: Error {}
    let mode: Mode
    /// The unit `-uitest-very-long-translation` repeats: about four lines in a box one line tall.
    static let filler = " and then a good deal more words follow it so that the translation is much longer than the box it came from"

    static let veryLongFiller = String(repeating: filler, count: 12)

    /// Passages the engine has been asked for since launch, so a flow can assert a repeat asks for none.
    static let passagesRequested = OSAllocatedUnfairLock(initialState: 0)

    func availability() async -> TranslationAvailability { mode == .missing ? .downloadable : .installed }
    func warmUp() async {}

    func translations(for passages: [Passage]) -> AsyncThrowingStream<(UUID, String), Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                for passage in passages {
                    switch mode {
                    case .missing: return continuation.finish(throwing: TranslationNotInstalled())
                    case .failing: return continuation.finish(throwing: Failure())
                    case .installed:
                        if let limit = UITestProfile.failAfter, Self.passagesRequested.withLock({ $0 }) >= limit {
                            return continuation.finish(throwing: Failure())
                        }
                        Self.passagesRequested.withLock { $0 += 1 }
                        try? await Task.sleep(for: UITestProfile.translationDelay)
                        continuation.yield((passage.id, "EN: \(passage.text)" + (UITestProfile.veryLongTranslation ? Self.veryLongFiller : "")))
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// Translates text to `"EN: <text>"` as the practice card's translator, following `-uitest-translator`
/// (installed answers; missing throws `TranslationNotInstalled`; failing fails).
struct FakeTextTranslator: TextTranslating {
    let mode: FakeTranslator.Mode

    func translate(_ text: String) async throws -> String {
        switch mode {
        case .installed: return "EN: \(text)"
        case .missing: throw TranslationNotInstalled()
        case .failing: throw FakeTranslator.Failure()
        }
    }
}

/// The phone's language model writing a character hook, replaced (`-uitest-hook`): see the list above.
struct UITestTextGenerator: TextGenerating {
    let mode: String
    let delay: Duration
    var holdUntilFile: String?

    func generate(instructions: String, prompt: String) async throws -> TextGeneration {
        if delay > .zero { try await Task.sleep(for: delay) }
        if let path = holdUntilFile {
            for _ in 0..<1200 where !FileManager.default.fileExists(atPath: path) { try await Task.sleep(for: .milliseconds(50)) }
        }
        switch mode {
        case "failcheck": return .text("A hook that names none of the parts.")
        default:
            // Parts with a listed meaning are the prompt's `- X means "gloss"` lines.
            let named = prompt.split(separator: "\n").compactMap { line -> String? in
                guard line.hasPrefix("- "), let range = line.range(of: " means \"") else { return nil }
                let gloss = line[range.upperBound...].dropLast()
                return "\(line[line.index(line.startIndex, offsetBy: 2)..<range.lowerBound]) is \(gloss)"
            }
            return .text(named.joined(separator: " and ") + ".")
        }
    }
}

/// The phone's language model, replaced (`-uitest-commenter`): see the list above.
struct UITestSentenceCommenter: SentenceCommenting {
    let mode: String
    let delay: Duration

    func availability(for language: String) async -> CommentAvailability {
        let reasons: [String: CommentAvailability.Reason] = [
            "unavailable-deviceNotEligible": .deviceNotEligible, "unavailable-notEnabled": .notEnabled,
            "unavailable-notReady": .notReady, "unavailable-languageUnsupported": .languageUnsupported]
        return reasons[mode].map { .unavailable($0) } ?? .available
    }

    func comment(on sentence: SentenceToComment) async throws -> SentenceComment {
        if mode == "slow" { try await Task.sleep(for: delay) }
        if mode == "failing" { throw SentenceCommentError() }
        return sentence.sentence.contains(sentence.word)
            ? SentenceComment(isRight: true, problem: nil)
            : SentenceComment(isRight: false, problem: "The test model wants the word in the sentence.")
    }
}

/// Reads as the base does, then rejects the first passage as picture-like, so a flow can tap its outline.
struct FirstPassageRejected: TextRecognizing {
    let base: any TextRecognizing

    func passages(in image: CGImage) async throws -> [Passage] {
        var found = try await base.passages(in: image)
        if !found.isEmpty { found[0].rejection = .pictureLike }
        return found
    }

    func reread(_ passages: [Passage], in image: CGImage, each: (RereadResult) async -> Void) async {
        await base.reread(passages, in: image, each: each)
    }
}

/// Sends no notification; the permission is as `-uitest-nudge` says.
struct FakeNudgeScheduler: NudgeScheduling {
    let allowed: Bool
    func requestPermission() async -> Bool { allowed }
    func replace(with fireDates: [Date]) async {}
}

/// Sets no system alarm; the permission is as `-uitest-alarm` says. `failing` refuses the first alarm it is asked to
/// set (both tries: the coordinator tries a refused schedule once more), `unregistered` accepts the first but never holds it,
/// `permission-off` reports alarms not allowed while setting them. A follow-up due within 15 s (a test ring) calls
/// `onRing` when due, as the system's alarm would start ringing.
actor FakeAlarmScheduler: AlarmScheduling {
    struct Refused: Error {}
    let allowed: Bool
    let reportsNotAllowed: Bool
    private var refusals: Int
    private var drops: Int
    private var held: Set<UUID> = []
    private var onRing: (@Sendable (UUID) async -> Void)?
    func sweep(keeping alarmIDs: Set<UUID>) async -> Int { 0 }

    init(allowed: Bool, refusesFirstSchedule: Bool, dropsFirstSchedule: Bool = false, reportsNotAllowed: Bool = false) {
        self.allowed = allowed
        self.reportsNotAllowed = reportsNotAllowed
        refusals = refusesFirstSchedule ? 2 : 0
        drops = dropsFirstSchedule ? 1 : 0
    }

    func whenRinging(_ body: @escaping @Sendable (UUID) async -> Void) { onRing = body }

    func requestPermission() async -> Bool { allowed }
    func permissionGranted() async -> Bool { allowed && !reportsNotAllowed }
    func schedule(_ alarm: Alarm, at next: Date) async throws {
        if refusals > 0 {
            refusals -= 1
            throw Refused()
        }
        if drops > 0 {
            drops -= 1
            return
        }
        held.insert(alarm.id)
    }
    func holds(_ alarm: Alarm, at next: Date) async -> Bool { held.contains(alarm.id) }
    func cancel(alarmID: UUID) async { held.remove(alarmID) }
    func hold(alarmID: UUID, at dates: [Date]) async throws {
        guard let date = dates.first else { return }
        let wait = date.timeIntervalSinceNow
        guard wait <= 15, let onRing else { return }
        Task {
            try? await Task.sleep(for: .seconds(max(wait, 0)))
            await onRing(alarmID)
        }
    }
    func release(alarmID: UUID) async {}
    func stopRinging(alarmID: UUID) async {}
}

/// Sends no notification; permission is given unless `-uitest-alarm permission-off` (notifications off too).
struct FakeAlarmNotifier: AlarmNotifying {
    let allowed: Bool
    func warn(alarm: Alarm, problem: AlarmProblem) async {}
    func setBackups(alarmID: UUID, _ backups: [AlarmBackup]) async {}
    func removeBackup(alarmID: UUID) async {}
    func requestPermission() async -> Bool { allowed }
    func permissionGranted() async -> Bool { allowed }
}

struct FakeCatalog: TranslationCatalog {
    func supportedLanguages() async -> [Locale.Language] {
        ["en", "fr", "de", "es", "ja", "zh-Hans"].map(Locale.Language.init(identifier:))
    }

    func availability(from source: Locale.Language, to target: Locale.Language) async -> TranslationAvailability {
        .installed
    }
}

#if !SHARE_EXTENSION
/// Photos the stand-in camera has taken since launch, with the zoom and focus point each carried; flows read the
/// last through `-uitest-probes` (`camera-photo`).
@MainActor
enum CameraRecorder {
    static var shots: [(zoom: CGFloat, focus: CGPoint?)] = []
}

/// Delivers the same photo each time, as a camera pointed at one sign would, and records the zoom and focus it was
/// taken with.
@MainActor
struct FixtureCamera: CameraStandIn {
    let path: String
    let allowed: Bool

    func photo(zoom: CGFloat, focus: CGPoint?) -> Data? {
        CameraRecorder.shots.append((zoom, focus))
        return FileManager.default.contents(atPath: path)
    }
}

#endif

/// What speech was asked for and how often voices were looked up since launch; flows read it through
/// `-uitest-probes` (`UITestProbes.swift`). One recorder serves every speech flow.
@MainActor
enum SpeechRecorder {
    static var requests: [(language: String, text: String)] = []
    /// `ProcessInfo.systemUptime` of the latest request: the same clock in the app and the test, so a flow can
    /// measure from its tap to the request.
    static var lastRequestUptime: TimeInterval = 0
    static var voiceLookups = 0
    /// Whether an utterance is in progress: a request not yet ended by its own finish, a stop or a newer request.
    static var isSpeaking = false
}

/// Speaks nothing, and records each request in `SpeechRecorder`; a speech lasts until it is stopped or twenty
/// seconds pass, so a test has time to see the "speaking" state, then stop it or leave the screen.
@MainActor
final class FakeSynthesizer: SpeechSynthesizing {
    private var finish: (@MainActor () -> Void)?
    private var timer: Task<Void, Never>?

    func speak(_ text: String, language: String, rate: Float, onFinish: @escaping @MainActor () -> Void) {
        SpeechRecorder.requests.append((language, text))
        SpeechRecorder.lastRequestUptime = ProcessInfo.processInfo.systemUptime
        stop()
        SpeechRecorder.isSpeaking = true
        finish = onFinish
        timer = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(20))
            if !Task.isCancelled { self?.stop() }
        }
    }

    func stop() {
        SpeechRecorder.isSpeaking = false
        timer?.cancel()
        let done = finish
        finish = nil
        done?()
    }
}
#if SHARE_EXTENSION
extension UITestProfile {
    /// The share extension never resets: the app's launch did, and the flow shares what the app holds.
    @MainActor static func resetAll() {}
}
#else
extension UITestProfile {
    /// `-uitest-no-scene-status-bar`: the scene does not report its status bar, as when a trigger cold-launches the app before a scene is active.
    static var skipsSceneStatusBar: Bool { ProcessInfo.processInfo.arguments.contains("-uitest-no-scene-status-bar") }
    static let keepArgument = "-uitest-keep"

    @MainActor private static var hasReset = false

    /// Every UI-test launch (any `-uitest-` argument, or `-keyboard-test-host`) starts from the same point: no list,
    /// telemetry, reports, word schedule or stand-in server files, and none of the app's or the App Group's defaults, so what a test
    /// finds does not depend on what ran before it. Runs once per process: the `@State` initialiser in `LiteracyApp` builds
    /// `AppServices.shared` before the app's `init()`, so the first call is the one in `AppServices.shared`, ahead of anything that reads state;
    /// `applyLaunchArguments` (which writes the group's defaults for the share extension) calls it again as a no-op.
    /// `-uitest-keep` skips it, for a launch that must find what the one before left. `rime/user` is `tools/test.sh`'s.
    @MainActor static func resetAll() {
        guard !hasReset else { return }
        hasReset = true
        let arguments = ProcessInfo.processInfo.arguments
        guard mayReplaceRealData, !arguments.contains(keepArgument),
              arguments.contains(where: { $0.hasPrefix("-uitest-") || $0 == KeyboardTestHost.launchArgument }) else { return }
        let files = FileManager.default
        let store = VocabularyStore.groupStoreURL(appGroupID: AppGroup.id)
        // What `tools/test.sh`'s scans read (the store's images, telemetry) is moved into `Documents/UITestArchive/<launch number>`,
        // not deleted, so the scans after a class still see every test's files. Telemetry under `Documents` keeps its name
        // there (the scan finds it); the rest is prefixed by where it came from. `tools/test.sh` empties the archive when a class or stall run starts.
        let archive = URL.documentsDirectory.appending(path: "UITestArchive")
        let launches = (try? files.contentsOfDirectory(atPath: archive.path))?.count ?? 0
        let slot = archive.appending(path: String(launches + 1))
        try? files.createDirectory(at: slot, withIntermediateDirectories: true)
        var moved = ["", "-shm", "-wal"].flatMap { suffix in [store.path + suffix, store.path + suffix + ".hidden"] }
            .map { (URL(fileURLWithPath: $0), "group-" + URL(fileURLWithPath: $0).lastPathComponent) }
        for name in ["Telemetry", "UITestServer", "Feedback"] { moved.append((URL.documentsDirectory.appending(path: name), name)) }
        for name in ["Telemetry", "Feedback"] { if let group = AppGroup.container { moved.append((group.appending(path: name), "group-" + name)) } }
        // Beside the store: SwiftData's external storage (the crops) and the read corrections; the word schedule is the group's own file.
        moved.append((store.deletingLastPathComponent().appending(path: ".\(store.deletingPathExtension().lastPathComponent)_SUPPORT"), "group-support"))
        moved.append((store.deletingLastPathComponent().appending(path: "ReadCorrections.json"), "group-ReadCorrections.json"))
        moved.append((WordScheduleFile.shared.url, "group-" + WordScheduleFile.shared.url.lastPathComponent))
        for (url, name) in moved { try? files.moveItem(at: url, to: slot.appending(path: name)) }
        if let bundle = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: bundle) }
        for suite in [AppGroup.id, "uitest-delivery"] { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
    }

    /// `-uitest-gate`: see the list above.
    private static var gateMode: String? { mayReplaceRealData ? UserDefaults.standard.string(forKey: "uitest-gate") : nil }

    @MainActor static let gateAuthorization: FakeGateAuthorization? = gateMode.map { FakeGateAuthorization(mode: $0) }
    static let gateBlocker: RecordingGateBlocker? = gateMode.map { RecordingGateBlocker(failsFirstLift: $0 == "unlock-failing") }

    /// Whether the gate's deck is the fixed one: every `-uitest-gate` mode but `refill`.
    static var gateHasFixedDeck: Bool { gateMode != nil && gateMode != "refill" }

    /// With `-uitest-gate` (and no `-uitest-keep`), the gate's deck is the fixed one; the launch reset left it nothing else.
    static func resetGate(defaults: UserDefaults) {
        guard gateHasFixedDeck, !ProcessInfo.processInfo.arguments.contains(keepArgument) else { return }
        let deck = (1...30).map { number in
            ["word": "词\(number)", "reading": "cí", "rightMeaning": "meaning \(number)",
             "shown": number % 2 == 0 ? "meaning \(number)" : "other \(number)"]
        }
        guard let data = try? JSONSerialization.data(withJSONObject: deck),
              let cards = try? JSONDecoder().decode([GateCard].self, from: data) else { return }
        Gate(defaults: defaults).refill(with: cards)
    }
}
#endif
#endif
