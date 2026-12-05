import AVFoundation

/// Speaks with the phone's installed voices. It plays with the silent switch on, because the
/// user asked to hear it, and works offline.
@MainActor
public final class SystemSpeechSynthesizer: NSObject, SpeechSynthesizing, AVSpeechSynthesizerDelegate {
    private var synthesizer = AVSpeechSynthesizer()
    private var finishers: [ObjectIdentifier: @MainActor () -> Void] = [:]

    public override init() {
        super.init()
        synthesizer.delegate = self
    }

    /// A stopped synthesizer can drop the utterance queued right after the stop, so each speech gets a new one.
    private func freshSynthesizer() {
        synthesizer.stopSpeaking(at: .immediate)
        synthesizer = AVSpeechSynthesizer()
        synthesizer.delegate = self
    }

    /// Whether a voice for the BCP-47 `language` is installed. It can block. `Speaker` calls it off the main thread.
    public nonisolated static let hasVoice: @Sendable (String) -> Bool = { AVSpeechSynthesisVoice(language: $0) != nil }

    public func speak(_ text: String, language: String, rate: Float, onFinish: @escaping @MainActor () -> Void) {
        freshSynthesizer()
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
        #endif
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * rate
        utterance.voice = AVSpeechSynthesisVoice(language: language)
        finishers[ObjectIdentifier(utterance)] = onFinish
        synthesizer.speak(utterance)
    }

    public func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    private func finished(_ utterance: ObjectIdentifier) {
        finishers.removeValue(forKey: utterance)?()
        #if os(iOS)
        // The previous speech ends after the next begins. Only the last one releases the session.
        if finishers.isEmpty {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        #endif
    }

    public nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in finished(id) }
    }

    public nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in finished(id) }
    }
}
