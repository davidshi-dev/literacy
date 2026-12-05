import Foundation
import Observation

/// Turns text into sound. The system implementation is `SystemSpeechSynthesizer`.
@MainActor
public protocol SpeechSynthesizing: AnyObject {
    /// Speaks `text` at `rate` times the normal speed. `onFinish` runs when it ends, stops or is interrupted.
    func speak(_ text: String, language: String, rate: Float, onFinish: @escaping @MainActor () -> Void)
    func stop()
}

/// Speaks words and passages in the learning language on request (010-speak-words). One item
/// speaks at a time. The caller's `id` identifies it, so its control can show that it speaks.
@MainActor @Observable
public final class Speaker {
    /// The `id` of the item being spoken, if any.
    public private(set) var speakingID: String?
    @ObservationIgnored private let synthesizer: any SpeechSynthesizing
    /// Whether a voice for a BCP-47 language is installed (`SystemSpeechSynthesizer.hasVoice`). Run it off the main
    /// thread: the system's lookup can block, and it once hung the app at launch until the watchdog killed it.
    @ObservationIgnored private let hasVoice: @Sendable (String) -> Bool
    @ObservationIgnored private var generation = 0
    /// Voice availability per speech language. Not observed: filling it while a
    /// view draws must not invalidate that view. Views observe `voicesEpoch`.
    @ObservationIgnored private var voices: [String: Bool] = [:]
    @ObservationIgnored private var lookups: [String: Task<Void, Never>] = [:]
    /// Bumped when the installed voices may have changed. A lookup that started before it is out of date.
    @ObservationIgnored private var voicesGeneration = 0
    @ObservationIgnored private let notifications: NotificationCenter
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []
    @ObservationIgnored private var resigned = false
    private var voicesEpoch = 0

    /// Posted when the installed voices change (`AVSpeechSynthesizer.availableVoicesDidChangeNotification`).
    public static let voicesChanged = Notification.Name("AVSpeechSynthesisAvailableVoicesDidChangeNotification")
    /// Posted when the app comes to the foreground, for example after the owner installs a voice in Settings.
    public static let appBecameActive = Notification.Name("UIApplicationDidBecomeActiveNotification")
    /// Posted when the app leaves the foreground. Only a return after this looks for voices again, so launch does not.
    public static let appWillResignActive = Notification.Name("UIApplicationWillResignActiveNotification")

    /// Posted when a call, an alarm or other audio interrupts this app's audio (`AVAudioSession.interruptionNotification`).
    public static let interrupted = Notification.Name("AVAudioSessionInterruptionNotification")
    private nonisolated static let interruptionTypeKey = "AVAudioSessionInterruptionTypeKey"
    private nonisolated static let interruptionBegan: UInt = 1

    public init(synthesizer: any SpeechSynthesizing, hasVoice: @escaping @Sendable (String) -> Bool,
                notifications: NotificationCenter = .default) {
        self.synthesizer = synthesizer
        self.hasVoice = hasVoice
        self.notifications = notifications
        observe(Self.voicesChanged) { $0.invalidateVoices() }
        observe(Self.appWillResignActive) { $0.resigned = true }
        observe(Self.appBecameActive) { speaker in
            if speaker.resigned { speaker.resigned = false; speaker.invalidateVoices() }
        }
        // Speech stops when an interruption begins and never resumes, so its end needs no handling.
        observers.append(notifications.addObserver(forName: Self.interrupted, object: nil, queue: .main) { [weak self] note in
            guard note.userInfo?[Self.interruptionTypeKey] as? UInt == Self.interruptionBegan else { return }
            MainActor.assumeIsolated { self?.stop() }
        })
    }

    private func observe(_ name: Notification.Name, _ handle: @escaping @MainActor (Speaker) -> Void) {
        observers.append(notifications.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { handle(self) } }
        })
    }

    isolated deinit {
        observers.forEach(notifications.removeObserver)
    }

    /// Whether a voice is installed for the language. Looked up once, off the main thread, until voices may have
    /// changed. Until the lookup answers, it says yes, so a launch never shows a speaker off or "no voice" by mistake.
    /// Views drawn meanwhile redraw when it answers.
    public func canSpeak(_ language: any LearningLanguage) -> Bool {
        _ = voicesEpoch
        let speech = language.speechLanguage
        if let known = voices[speech] { return known }
        lookUp(speech)
        return true
    }

    private func lookUp(_ speech: String) {
        guard lookups[speech] == nil else { return }
        let generation = voicesGeneration
        let hasVoice = hasVoice
        lookups[speech] = Task { [weak self] in
            let found = await Task.detached(priority: .userInitiated) { hasVoice(speech) }.value
            guard let self else { return }
            lookups[speech] = nil
            if generation == voicesGeneration { voices[speech] = found }
            voicesEpoch += 1
        }
    }

    /// Waits for the lookups in progress (tests).
    func settled() async {
        while let lookup = lookups.values.first { await lookup.value }
    }

    private func invalidateVoices() {
        voices = [:]
        voicesGeneration += 1
        voicesEpoch += 1
    }

    /// Starts speaking `text` and replaces anything speaking. If `id` is already speaking, it stops instead.
    public func toggle(_ text: String, id: String, in language: any LearningLanguage, rate: Float = 1) {
        guard canSpeak(language) else { return }
        let wasSpeaking = speakingID == id
        stop()
        guard !wasSpeaking else { return }
        generation += 1
        let mine = generation
        speakingID = id
        synthesizer.speak(text, language: language.speechLanguage, rate: rate) { [weak self] in
            // A replaced utterance ends after the new one starts. Only its own end clears the state.
            guard let self, generation == mine else { return }
            speakingID = nil
        }
    }

    public func stop() {
        generation += 1
        speakingID = nil
        synthesizer.stop()
    }
}
