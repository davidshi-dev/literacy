import AVFoundation
import Foundation
import Speech

/// Listens with the on-device `SpeechAnalyzer`. It closes on a pause: no new words for `pause` seconds after some,
/// or `maxSeconds` in all. Not run in tests (no microphone); the phone measures it.
public final class SystemSpeechListener: SpeechListening, @unchecked Sendable {
    private let pause: Double, maxSeconds: Double
    public init(pause: Double = 1.5, maxSeconds: Double = 30) { self.pause = pause; self.maxSeconds = maxSeconds }

    private final class Heard: @unchecked Sendable {
        private let lock = NSLock()
        private var _text = "", _changed = Date()
        var text: String { lock.withLock { _text } }
        var changed: Date { lock.withLock { _changed } }
        func set(_ t: String) { lock.withLock { if t != _text { _text = t; _changed = Date() } } }
    }

    public func listen(language: String) async throws -> String? {
        let transcriber = SpeechTranscriber(locale: Locale(identifier: language), transcriptionOptions: [],
                                            reportingOptions: [.volatileResults], attributeOptions: [])
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else { return nil }
        let heard = Heard()
        let results = Task { do { for try await r in transcriber.results { heard.set(String(r.text.characters)) } } catch {} }

        let engine = AVAudioEngine()
        let input = engine.inputNode.outputFormat(forBus: 0)
        guard let converter = AVAudioConverter(from: input, to: format) else { return nil }
        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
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
        #if os(iOS)
        let audio = AVAudioSession.sharedInstance()
        try audio.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker, .duckOthers])
        try audio.setActive(true)
        #endif
        try engine.start()
        try await analyzer.start(inputSequence: stream)

        let began = Date()
        while !Task.isCancelled, Date().timeIntervalSince(began) < maxSeconds,
              heard.text.isEmpty || Date().timeIntervalSince(heard.changed) < pause {
            try? await Task.sleep(for: .milliseconds(200))
        }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        continuation.finish()
        if Task.isCancelled { await analyzer.cancelAndFinishNow(); results.cancel(); return nil }
        try await analyzer.finalizeAndFinishThroughEndOfInput()
        await results.value
        return heard.text.isEmpty ? nil : heard.text
    }
}
