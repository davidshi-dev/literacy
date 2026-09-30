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

    public init(synthesizer: any SpeechSynthesizing) {
        self.synthesizer = synthesizer
    }

    public func canSpeak(_ language: any LearningLanguage) -> Bool {
        synthesizer.hasVoice(for: language.speechLanguage)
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
