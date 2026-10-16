import Foundation
import Testing
@testable import LiteracyKit

@MainActor
final class FakeSynthesizer: SpeechSynthesizing {
    var voices: Set<String> = ["zh-CN"]
    var spoken: [(text: String, language: String)] = []
    var stopCount = 0
    var lookups = 0
    private var finishers: [@MainActor () -> Void] = []

    func hasVoice(for language: String) -> Bool { lookups += 1; return voices.contains(language) }

    func speak(_ text: String, language: String, onFinish: @escaping @MainActor () -> Void) {
        spoken.append((text, language))
        finishers.append(onFinish)
    }

    /// Like the system: stopping ends the running utterance, whose callback then fires.
    func stop() {
        stopCount += 1
        finishers.forEach { $0() }
        finishers = []
    }

    func finishLast() {
        finishers.popLast()?()
    }
}

@MainActor
struct SpeakerTests {
    let synthesizer = FakeSynthesizer()
    let chinese = SimplifiedChinese(dictionary: FakeDictionary(words: []))

    @Test func speaksInTheLearningLanguagesVoice() {
        let speaker = Speaker(synthesizer: synthesizer)
        speaker.toggle("天气", id: "a", in: chinese)
        #expect(synthesizer.spoken.map(\.text) == ["天气"])
        #expect(synthesizer.spoken.map(\.language) == [chinese.speechLanguage])
        #expect(speaker.speakingID == "a")
    }

    @Test func tappingTheSpeakingItemStopsIt() {
        let speaker = Speaker(synthesizer: synthesizer)
        speaker.toggle("天气", id: "a", in: chinese)
        speaker.toggle("天气", id: "a", in: chinese)
        #expect(speaker.speakingID == nil)
        #expect(synthesizer.spoken.count == 1)
    }

    @Test func startingAnotherReplacesTheFirst() {
        let speaker = Speaker(synthesizer: synthesizer)
        speaker.toggle("天气", id: "a", in: chinese)
        speaker.toggle("很好", id: "b", in: chinese)
        #expect(speaker.speakingID == "b")
        #expect(synthesizer.spoken.map(\.text) == ["天气", "很好"])
        synthesizer.finishLast()
        #expect(speaker.speakingID == nil)
    }

    @Test func finishingClearsTheSpeakingItem() {
        let speaker = Speaker(synthesizer: synthesizer)
        speaker.toggle("天气", id: "a", in: chinese)
        synthesizer.finishLast()
        #expect(speaker.speakingID == nil)
    }

    @Test func stopEndsSpeech() {
        let speaker = Speaker(synthesizer: synthesizer)
        speaker.toggle("天气", id: "a", in: chinese)
        let before = synthesizer.stopCount
        speaker.stop()
        #expect(speaker.speakingID == nil)
        #expect(synthesizer.stopCount == before + 1)
    }

    @Test func withoutAVoiceNothingSpeaks() {
        synthesizer.voices = []
        let speaker = Speaker(synthesizer: synthesizer)
        #expect(!speaker.canSpeak(chinese))
        speaker.toggle("天气", id: "a", in: chinese)
        #expect(synthesizer.spoken.isEmpty)
        #expect(speaker.speakingID == nil)
    }

    @Test func chineseUsesMainlandVoice() {
        #expect(chinese.speechLanguage == "zh-CN")
    }

    @Test func looksUpTheVoiceOncePerLanguageNotPerAsk() {
        let speaker = Speaker(synthesizer: synthesizer)
        for _ in 0..<100 { _ = speaker.canSpeak(chinese) }
        #expect(synthesizer.lookups == 1)
    }

    @Test func looksAgainWhenVoicesChangeOrTheAppComesBackFromAnotherApp() {
        let center = NotificationCenter()
        let speaker = Speaker(synthesizer: synthesizer, notifications: center)
        #expect(speaker.canSpeak(chinese))
        synthesizer.voices = []
        center.post(name: Speaker.voicesChanged, object: nil)
        #expect(!speaker.canSpeak(chinese))
        synthesizer.voices = ["zh-CN"]
        center.post(name: Speaker.appWillResignActive, object: nil)
        center.post(name: Speaker.appBecameActive, object: nil)
        #expect(speaker.canSpeak(chinese))
        #expect(synthesizer.lookups == 3)
    }

    @Test func becomingActiveAtLaunchDoesNotLookAgain() {
        let center = NotificationCenter()
        let speaker = Speaker(synthesizer: synthesizer, notifications: center)
        #expect(speaker.canSpeak(chinese))
        center.post(name: Speaker.appBecameActive, object: nil)
        #expect(speaker.canSpeak(chinese))
        #expect(synthesizer.lookups == 1)
    }

    /// An audio interruption as `AVAudioSession` posts it: began, or ended with or without the resume hint.
    private func interruption(_ type: UInt, resume: Bool = false) -> [AnyHashable: Any] {
        var info: [AnyHashable: Any] = ["AVAudioSessionInterruptionTypeKey": type]
        if type == 0 { info["AVAudioSessionInterruptionOptionKey"] = resume ? UInt(1) : UInt(0) }
        return info
    }

    @Test(arguments: [false, true])
    func anInterruptionStopsSpeechAndItIsNotResumed(resumeHint: Bool) {
        let center = NotificationCenter()
        let speaker = Speaker(synthesizer: synthesizer, notifications: center)
        speaker.toggle("天气", id: "a", in: chinese)
        let before = synthesizer.stopCount
        center.post(name: Speaker.interrupted, object: nil, userInfo: interruption(1))
        #expect(speaker.speakingID == nil)
        #expect(synthesizer.stopCount == before + 1)
        center.post(name: Speaker.interrupted, object: nil, userInfo: interruption(0, resume: resumeHint))
        #expect(speaker.speakingID == nil)
        #expect(synthesizer.spoken.count == 1)
    }

    @Test func theEndOfAnInterruptionDoesNotStopSpeechTheUserStartedAfterwards() {
        let center = NotificationCenter()
        let speaker = Speaker(synthesizer: synthesizer, notifications: center)
        center.post(name: Speaker.interrupted, object: nil, userInfo: interruption(1))
        speaker.toggle("天气", id: "a", in: chinese)
        center.post(name: Speaker.interrupted, object: nil, userInfo: interruption(0, resume: true))
        #expect(speaker.speakingID == "a")
    }

    /// Speech is asked for at the voice's normal pace: no speech source sets an utterance's rate, pitch or volume.
    @Test func speechSourcesDoNotOverrideRatePitchOrVolume() throws {
        let speechFiles: Set = ["Speaker.swift", "SystemSpeechSynthesizer.swift", "SpeakButton.swift"]
        // Any assignment to these properties, and any of AVFoundation's rate constants.
        let assignment = try Regex(#"\.(rate|pitchMultiplier|volume)\s*="#)
        let rateConstant = try Regex(#"AVSpeechUtterance(Maximum|Minimum|Default)SpeechRate"#)
        var seen: Set<String> = []
        let hits = try SourceScan.hits { name, source in
            guard speechFiles.contains(name) else { return [] }
            seen.insert(name)
            return [assignment, rateConstant].flatMap { source.matches(of: $0).map { String($0.0) } }
        }
        #expect(seen == speechFiles, "the scan reached the speech sources")
        #expect(hits.isEmpty, "no pace, pitch or volume override: \(hits)")
    }
}
