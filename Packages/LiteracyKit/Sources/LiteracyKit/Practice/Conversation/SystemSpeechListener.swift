import AVFoundation
import Foundation
import Speech

/// Listens with the on-device `SpeechAnalyzer`. It closes on a pause: no new words for `pause` seconds after some,
/// or `maxSeconds` in all. Not run in tests (no microphone); the phone measures it.
public final class SystemSpeechListener: SpeechListening, @unchecked Sendable {
    private let pause: Double, maxSeconds: Double
    public init(pause: Double = 1.5, maxSeconds: Double = 30) { self.pause = pause; self.maxSeconds = maxSeconds }

    public func listen(language: String) async throws -> String? {
        let transcriber = SpeechTranscriber(locale: Locale(identifier: language), transcriptionOptions: [],
                                            reportingOptions: [.volatileResults], attributeOptions: [])
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else { return nil }
        let heard = LockedBox("")
        let results = Task { do { for try await r in transcriber.results { heard.value = String(r.text.characters) } } catch {} }

        let engine = AVAudioEngine()
        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        // One teardown for every exit (return, throw, cancel). Safe to run when nothing was started.
        defer {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
            continuation.finish()
            results.cancel()
            #if os(iOS)
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            #endif
        }
        // The session must be recording before the input format is read, or the tap raises.
        #if os(iOS)
        let audio = AVAudioSession.sharedInstance()
        try audio.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker, .duckOthers])
        try audio.setActive(true)
        #endif
        let input = engine.inputNode.outputFormat(forBus: 0)
        guard input.channelCount > 0, input.sampleRate > 0 else { return nil }
        guard let converter = AVAudioConverter(from: input, to: format) else { return nil }
        engine.inputNode.installTap(onBus: 0, bufferSize: 4096, format: input) { buffer, _ in
            let capacity = AVAudioFrameCount(Double(buffer.frameLength) * format.sampleRate / input.sampleRate) + 1
            guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return }
            var given = false
            converter.convert(to: out, error: nil) { _, status in
                if given { status.pointee = .noDataNow; return nil }
                given = true; status.pointee = .haveData; return buffer
            }
            continuation.yield(AnalyzerInput(buffer: out))
        }
        do {
            try engine.start()
            try await analyzer.start(inputSequence: stream)
            var rule = PauseRule(pause: pause, maxSeconds: maxSeconds, began: Date().timeIntervalSince1970)
            while !Task.isCancelled {
                let now = Date().timeIntervalSince1970
                if rule.shouldClose(text: heard.value, now: now) { break }
                try? await Task.sleep(for: .milliseconds(200))
            }
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
            continuation.finish()
            if Task.isCancelled { await analyzer.cancelAndFinishNow(); return nil }
            try await analyzer.finalizeAndFinishThroughEndOfInput()
            await results.value
            return heard.value.isEmpty ? nil : heard.value
        } catch {
            await analyzer.cancelAndFinishNow()
            throw error
        }
    }
}

final class LockedBox: @unchecked Sendable {
    private let lock = NSLock()
    private var _value: String
    init(_ v: String) { _value = v }
    var value: String {
        get { lock.withLock { _value } }
        set { lock.withLock { _value = newValue } }
    }
}

/// When listening ends: `pause` seconds with no new words after some, or `maxSeconds` in all. Time is passed in.
struct PauseRule {
    let pause: Double, maxSeconds: Double, began: Double
    private var text = "", changedAt: Double
    init(pause: Double, maxSeconds: Double, began: Double) {
        self.pause = pause; self.maxSeconds = maxSeconds; self.began = began; changedAt = began
    }
    mutating func shouldClose(text t: String, now: Double) -> Bool {
        if t != text { text = t; changedAt = now }
        return now - began >= maxSeconds || (!text.isEmpty && now - changedAt >= pause)
    }
}
