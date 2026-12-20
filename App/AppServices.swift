import CoreGraphics
import Foundation
import LiteracyKit
import Observation
import WidgetKit

/// Long-lived services shared by the screens.
@MainActor @Observable
final class AppServices {
    /// One per process: the app's screens and the background card intent share it.
    static let shared: AppServices = {
        Fake.resetAll()   // a UI-test launch starts from nothing, before anything below reads it
        return AppServices(openStore: AppServices.openAppStore)
    }()

    /// The To Learn store. While `storeError` is set this is an empty in-memory stand-in that nothing
    /// may save to; the recovery screen covers the app until a retry opens the real one.
    private(set) var store: VocabularyStore
    /// Why the To Learn store couldn't be opened, or nil when it is open.
    private(set) var storeError: String?
    let languages: LanguageSettings
    /// Speaks words and passages in the learning language (010-speak-words).
    let speaker = Speaker(synthesizer: AppServices.synthesizer, hasVoice: AppServices.hasVoice)
    /// How the user practises (011-word-practice): shared with setup and settings.
    let practicePreferences = PracticePreferences(defaults: AppGroup.defaults)
    #if !SHARE_EXTENSION   // the share extension builds without the gate's files
    /// The app gate's system pieces (016-app-gate-practice), resolved once: the UI-test stand-ins in a gate test launch.
    let gateAuthorization: any GateAuthorizing = AppServices.resolvedGateAuthorization
    let gateBlocker: any GateBlocking = AppServices.resolvedGateBlocker
    /// Set while `refreshGate` runs; `gateRefreshAgain` asks the running one for another pass instead of starting a second.
    @ObservationIgnored var gateRefreshing = false
    @ObservationIgnored var gateRefreshAgain = false
    #endif

    /// The daily talk reminder's notifications (013): the system's, or the UI tests' stand-in.
    #if !SHARE_EXTENSION
    let nudgeScheduler: any NudgeScheduling = AppServices.resolvedNudgeScheduler
    #endif
    /// Set when the user taps the reminder; the root view opens Talk and clears it.
    var talkRequested = false
    /// Set when the user taps an alarm warning or backup notification; the root view shows the Alarms tab and clears it.
    var alarmsRequested = false

    /// What the practice screen and the bottom bar show; nil when the list can't be read.
    func practiceCounts() async -> PracticeCounts? {
        try? await store.practiceCounts(language: languages.language.id, native: languages.native.minimalIdentifier,
                                        newPerDay: practicePreferences.newPerDay, clock: SystemWallClock())
    }

    /// This list's weekly progress (020); nil when the list can't be read.
    func progressReport() async -> ProgressReport? {
        try? await store.progress(language: languages.language.id, native: languages.native.minimalIdentifier,
                                  clock: SystemWallClock())
    }

    /// A practice session as the user set it up, in the current languages.
    func practiceSession(learnMore: Bool = false) -> PracticeSession {
        PracticeSession(configuration: SessionConfiguration(practicePreferences, beyondDailyLimit: learnMore),
                        store: store, language: languages.language, errors: errorReporter,
                        native: languages.native.minimalIdentifier, translator: Self.textTranslator(languages), commenter: Self.commenter,
                        wordOfTheHour: wordOfTheHour, hidden: HiddenSentences(defaults: AppGroup.defaults),
                        startLevel: StartLevel(defaults: AppGroup.defaults), events: events)
    }

    /// A conversation (013): the phone's language model and microphone, or the UI tests' stand-ins.
    func conversationSession() -> ConversationSession {
        ConversationSession(model: Fake.talk?.model ?? SystemTutorModel(languageName: languages.language.displayName),
                            store: store, language: languages.language, errors: errorReporter,
                            native: languages.native.minimalIdentifier)
    }

    var conversationListener: any SpeechListening { Fake.talk?.listener ?? SystemSpeechListener() }
    /// The stand-ins neither speak nor ask for the microphone.
    var conversationIsStandIn: Bool { Fake.talk != nil }
    var conversationMicRefused: Bool { Fake.talkMicRefused }

    /// One queue for every hook write, so they run one at a time and a repeated character is written once (#138).
    private let hookQueue = HookWriteQueue()
    /// The hook under each character's breakdown (022): the phone's language model, or the UI tests' stand-in.
    var characterHooks: CharacterHooks {
        CharacterHooks(store: store, language: languages.language, native: languages.native,
                       generator: Fake.textGenerator ?? SystemTextGenerator(), queue: hookQueue)
    }

    /// Sends a failure to telemetry, tagged with the current pair.
    var errorReporter: ErrorReporter {
        ErrorReporter(writer: telemetry, languagePairID: languages.pairID, appVersion: AppVersion.current)
    }

    /// Records the usage events (007-telemetry-logging Story 7) into the same folder as the rest of telemetry.
    var events: EventRecorder {
        .usage(writer: telemetry)
    }

    /// The waking hours and the month's set size (017-daily-word), shared with setup.
    let wordOfTheHourSettings = WordOfTheHourSettings(defaults: AppGroup.defaults)

    /// The word of the hour for the current pair.
    private var wordOfTheHour: WordOfTheHourService {
        WordOfTheHourService(file: .shared, store: store, language: languages.language,
                             native: languages.native.minimalIdentifier, hours: wordOfTheHourSettings)
    }

    /// Makes the words shown so far To Learn entries, off the main actor. A run already going is awaited, not repeated,
    /// so the app becoming active and the list's load share one. A failure is reported and the app carries on.
    func collectWordsDue() async {
        if let collecting { return await collecting.value }
        let service = wordOfTheHour, errors = errorReporter
        let task = Task.detached { do { try await service.collectDue() } catch { errors.record(error, stage: "word-of-the-hour") } }
        collecting = task
        await task.value
        collecting = nil
    }
    @ObservationIgnored private var collecting: Task<Void, Never>?

    /// The waking hours or the language pair changed: the words planned for later are dropped, so the widgets plan
    /// afresh, and the widgets are asked to reload.
    func wordPlanChanged() {
        let service = wordOfTheHour, errors = errorReporter
        Task.detached(priority: .utility) {
            do { try await service.resetFuture() } catch { errors.record(error, stage: "word-of-the-hour") }
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    /// The list row for a widget's word, found off the main actor; nil when the list has none or the link is for
    /// another language pair (a word is collected before its widget shows it).
    func listItem(for link: WordLink) async -> EntryListItem? {
        let language = languages.language, native = languages.native.minimalIdentifier
        guard link.language == language.id, link.native == native else { return nil }
        let items = try? await store.listItems(in: language, native: native, list: nil, words: [link.text])
        return items?.first
    }

    /// Translates a read card's sentence on-device, from the learning language to the native one; the UI tests' stand-in
    /// in a debug run that chose one.
    private static func textTranslator(_ languages: LanguageSettings) -> any TextTranslating {
        Fake.textTranslator ?? AppleTranslator(source: languages.language.locale, target: languages.native, sampleText: languages.language.sampleText)
    }

    /// The phone's language model, which comments on a sentence the user wrote; the UI tests' stand-in in a debug run that chose one.
    private static var commenter: any SentenceCommenting {
        Fake.commenter ?? SystemSentenceCommenter()
    }

    /// One pipeline, so the translation engine warmed at launch is the one captures use.
    /// Rebuilt when the language pair changes, so it applies to the next screenshot.
    var pipeline: CapturePipeline {
        if let built, built.pair == languages.pair { return built.pipeline }
        let pipeline = CapturePipeline(language: languages.language, native: languages.native, store: store,
                                       engine: Fake.translator, recognizing: Fake.recognizing(language: languages.language))
        built = (languages.pair, pipeline)
        return pipeline
    }
    @ObservationIgnored private var built: (pair: LanguagePair, pipeline: CapturePipeline)?

    var segmenter: any WordSegmenting { languages.language.segmenter }

    /// The status bar's share of the screen's height, as iOS reports it: the strip of a capture-trigger screenshot
    /// that is not read (008). The app saves it whenever its scene becomes active, so a trigger that cold-launches
    /// the app before any scene is active uses the last one seen. Only a capture before a scene was ever active is read whole.
    var statusBarFraction: CGFloat {
        get { CGFloat(UserDefaults.standard.double(forKey: "statusBarFraction")) }
        set { UserDefaults.standard.set(Double(newValue), forKey: "statusBarFraction") }
    }

    /// A capture of `image` in the current languages, however it will be shown.
    func captureSession(for image: CGImage, origin: CaptureOrigin = .screenshot) -> CaptureSession {
        CaptureSession(image: image, origin: origin, skippingTop: origin == .screenshot ? statusBarFraction : 0, pipeline: pipeline, language: languages.language,
                       native: languages.native.minimalIdentifier, store: store, telemetry: captureTelemetry,
                       collectionGate: Fake.collectionGate)
    }

    /// A capture of shared text.
    func captureSession(forText text: String) -> CaptureSession {
        CaptureSession(text: text, pipeline: pipeline, language: languages.language,
                       native: languages.native.minimalIdentifier, store: store, telemetry: captureTelemetry,
                       collectionGate: Fake.collectionGate)
    }

    private var captureTelemetry: CaptureTelemetry {
        CaptureTelemetry(languagePairID: languages.pairID, appVersion: AppVersion.current, writer: telemetry)
    }

    /// How the store is opened; the share extension passes one that never creates it (002-viewing-capture).
    private let openStore: @MainActor () throws -> VocabularyStore

    /// Where capture telemetry goes: the app's folder, or the group's for the share extension.
    private let telemetry: TelemetryWriter

    /// Sends telemetry to the owner's server (007-telemetry-logging). Without a server in the build it sends nothing.
    let delivery: TelemetryDelivery

    init(telemetry: TelemetryWriter = .app, openStore: @escaping @MainActor () throws -> VocabularyStore) {
        self.telemetry = telemetry
        self.openStore = openStore
        let delivery = TelemetryDelivery(
            stores: [.app, .group], feedback: .group, server: InstallIdentity.main.server, installID: InstallIdentity.main.id,
            appVersion: AppVersion.current, defaults: Self.deliveryDefaults
        ) { onReply in Self.deliveryTransport(onReply: onReply) }
        self.delivery = delivery
        for writer in [TelemetryWriter.app, .group] { writer.onFinished { Task.detached(priority: .utility) { await delivery.flush() } } }
        Task.detached(priority: .utility) {
            // Reports kept in the app's Documents before 006 #95 move first, so this flush sends them.
            FeedbackStore.group.adopt(from: URL.documentsDirectory.appending(path: "Feedback"))
            await delivery.flush()
        }
        do {
            store = try openStore()
        } catch {
            store = Self.standIn()
            storeError = "\(error)"
        }
        do {
            languages = try LanguageSettings()
        } catch {
            fatalError("Bundled dictionary missing: \(error)")
        }
        Fake.seed(store: storeError == nil ? store : nil, languages: languages, practice: practicePreferences)
        languages.onPairSaved = { [weak self] in
            guard let self else { return }
            wordPlanChanged()
        }
        languages.onPairChosen = { [weak self] in
            guard let self else { return }
            events.record(UsageEvents.languageChanged.name, ["learning": .id(languages.language.id),
                                                                         "native": .id(languages.native.minimalIdentifier)])
        }
        warmUp()
        Task { [languages] in
            await languages.resetNativeIfUnsupported(catalog: Self.catalog)
        }
    }

    /// Tries to open the To Learn store again. Opening never deletes, resets or recreates the store file.
    func retryStore() {
        do {
            store = try openStore()
            storeError = nil
            built = nil   // the pipeline holds the store
        } catch {
            storeError = "\(error)"
        }
    }

    /// Load the translation model now (~1 s on first use) so it overlaps reading the
    /// screenshot rather than following it. Again after the native language changes.
    func warmUp() {
        Task { [pipeline] in await pipeline.warmUp() }
    }

    /// The shared store. Opening never deletes, resets or recreates a store file.
    static func openAppStore() throws -> VocabularyStore {
        if Fake.storeFailsOnce { throw StoreUnreadable() }
        if try Fake.setsTheGroupStoreAside(VocabularyStore.groupStoreURL(appGroupID: AppGroup.id)) { throw StoreUnreadable() }
        return try VocabularyStore.shared(appGroupID: AppGroup.id)
    }

    /// The system's speech, or the UI tests' stand-in for it.
    private static var synthesizer: any SpeechSynthesizing {
        Fake.synthesizer ?? SystemSpeechSynthesizer()
    }

    /// Whether a voice is installed: the system's answer, or the UI tests' stand-in for it.
    private static var hasVoice: @Sendable (String) -> Bool {
        Fake.hasVoice ?? SystemSpeechSynthesizer.hasVoice
    }

    /// Which languages can be translated: the system's, or the UI tests' list (the simulator reports none).
    static var catalog: any TranslationCatalog {
        Fake.catalog ?? SystemTranslationCatalog()
    }

    /// Test-translates with the current pair's language pack: the system's, or the UI tests' stand-in for it.
    static func checkPack(_ languages: LanguageSettings) async -> PackCheck {
        if let fake = Fake.packCheck(sample: languages.language.sampleText) { return fake }
        return await AppleTranslator(source: languages.language.locale, target: languages.native,
                                     sampleText: languages.language.sampleText).checkPack()
    }

    /// A report was saved, edited or deleted: send what is waiting now, off the main actor. An upload in flight for
    /// `id` is cancelled first, so an edited report goes again with its new content.
    func reportChanged(_ id: UUID? = nil) {
        let delivery = delivery
        Task.detached(priority: .utility) {
            if let id { await delivery.requeue(id) }
            await delivery.flush()
        }
    }

    /// Where the delivery keeps its daily count: the group's defaults, or the UI tests' own.
    private static var deliveryDefaults: UserDefaults {
        Fake.deliveryDefaults ?? AppGroup.defaults
    }

    /// The background session, or the UI tests' stand-in server.
    private static func deliveryTransport(
        onReply: @escaping @Sendable (DeliveryItem.Payload, DeliveryReply) -> Void
    ) -> DeliveryTransport {
        Fake.serverTransport(onReply: onReply) ?? BackgroundTransport(onReply: onReply)
    }

    /// The simulator's `-uitest-store unreadable`.
    private struct StoreUnreadable: Error, CustomStringConvertible {
        var description: String { "The To Learn list could not be opened (test stand-in)." }
    }

    private static func standIn() -> VocabularyStore {
        do { return try VocabularyStore.inMemory() } catch { fatalError("Couldn't create a stand-in store: \(error)") }
    }
}

#if DEBUG
private typealias Fake = UITestProfile
#else
/// A release build has no stand-ins: each choice falls through to the real service.
private enum Fake {
    static var textTranslator: (any TextTranslating)? { nil }
    static var commenter: (any SentenceCommenting)? { nil }
    static var talk: (model: any TutorModel, listener: any SpeechListening)? { nil }
    static var textGenerator: (any TextGenerating)? { nil }
    static var translator: PassageTranslating? { nil }
    static var synthesizer: (any SpeechSynthesizing)? { nil }
    static var hasVoice: (@Sendable (String) -> Bool)? { nil }
    static var catalog: (any TranslationCatalog)? { nil }
    static var deliveryDefaults: UserDefaults? { nil }
    static var storeFailsOnce: Bool { false }
    static var talkMicRefused: Bool { false }
    static var collectionGate: CollectionGate { .open }
    static func packCheck(sample: String) -> PackCheck? { nil }
    static func serverTransport(onReply: @escaping @Sendable (DeliveryItem.Payload, DeliveryReply) -> Void) -> DeliveryTransport? { nil }
    static func recognizing(language: any LearningLanguage) -> ((any TextRecognizing) -> any TextRecognizing)? { nil }
    static func setsTheGroupStoreAside(_ group: URL) throws -> Bool { false }
    static func seed(store: VocabularyStore?, languages: LanguageSettings, practice: PracticePreferences) {}
    static func resetAll() {}
}
#endif
