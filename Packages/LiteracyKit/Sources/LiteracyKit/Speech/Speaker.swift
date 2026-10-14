import Foundation
import Observation

/// Turns text into sound. The system implementation is `SystemSpeechSynthesizer`.
@MainActor
public protocol SpeechSynthesizing: AnyObject {
    /// Whether a voice for the BCP-47 `language` is installed.
    func hasVoice(for language: String) -> Bool
    /// Speaks `text`; `onFinish` runs when it ends, is stopped or is interrupted.
    func speak(_ text: String, language: String, onFinish: @escaping @MainActor () -> Void)
    func stop()
}

/// Speaks words and passages in the learning language on request (010-speak-words). One item
/// speaks at a time, identified by the caller's `id` so its control can show it is speaking.
@MainActor @Observable
public final class Speaker {
    /// The `id` of the item being spoken, if any.
    public private(set) var speakingID: String?
    @ObservationIgnored private let synthesizer: any SpeechSynthesizing
    @ObservationIgnored private var generation = 0
    /// Voice availability per speech language. Not observed: filling it while a
    /// view draws must not invalidate that view. `voicesEpoch` is what views observe.
    @ObservationIgnored private var voices: [String: Bool] = [:]
    @ObservationIgnored private let notifications: NotificationCenter
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []
    @ObservationIgnored private var resigned = false
    private var voicesEpoch = 0

    /// Posted when the installed voices change (`AVSpeechSynthesizer.availableVoicesDidChangeNotification`).
    public static let voicesChanged = Notification.Name("AVSpeechSynthesisAvailableVoicesDidChangeNotification")
    /// Posted when the app comes to the foreground, e.g. after installing a voice in Settings.
    public static let appBecameActive = Notification.Name("UIApplicationDidBecomeActiveNotification")
    /// Posted when the app leaves the foreground; only coming back after this looks for voices again, so launching does not.
    public static let appWillResignActive = Notification.Name("UIApplicationWillResignActiveNotification")

    /// Posted when a call, an alarm or other audio interrupts this app's audio (`AVAudioSession.interruptionNotification`).
    public static let interrupted = Notification.Name("AVAudioSessionInterruptionNotification")
    private static let interruptionTypeKey = "AVAudioSessionInterruptionTypeKey"
    private static let interruptionBegan: UInt = 1

    public init(synthesizer: any SpeechSynthesizing, notifications: NotificationCenter = .default) {
        self.synthesizer = synthesizer
        self.notifications = notifications
        observe(Self.voicesChanged) { $0.invalidateVoices() }
        observe(Self.appWillResignActive) { $0.resigned = true }
        observe(Self.appBecameActive) { speaker in
            if speaker.resigned { speaker.resigned = false; speaker.invalidateVoices() }
        }
        // Speech stops when an interruption begins and is never resumed, so its end needs no handling.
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

    /// Whether a voice is installed for the language; looked up once until voices may have changed.
    public func canSpeak(_ language: any LearningLanguage) -> Bool {
        _ = voicesEpoch
        let speech = language.speechLanguage
        if let known = voices[speech] { return known }
        let found = synthesizer.hasVoice(for: speech)
        voices[speech] = found
        return found
    }

    private func invalidateVoices() {
        voices = [:]
        voicesEpoch += 1
    }

    /// Starts speaking `text`, replacing anything speaking; stops instead when `id` is already speaking.
    public func toggle(_ text: String, id: String, in language: any LearningLanguage) {
        guard canSpeak(language) else { return }
        let wasSpeaking = speakingID == id
        stop()
        guard !wasSpeaking else { return }
        generation += 1
        let mine = generation
        speakingID = id
        synthesizer.speak(text, language: language.speechLanguage) { [weak self] in
            // A replaced utterance ends after the new one starts; only its own end clears the state.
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
