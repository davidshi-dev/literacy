import Foundation
import Testing
@testable import LiteracyKit

/// The installed voices as the system reports them; records each lookup and whether one ran on the main thread.
final class FakeVoices: @unchecked Sendable {
    private let lock = NSLock()
    private var installed: Set<String> = ["zh-CN"]
    private var count = 0
    private var onMain = false

    var voices: Set<String> {
        get { lock.withLock { installed } }
        set { lock.withLock { installed = newValue } }
    }
    var lookups: Int { lock.withLock { count } }
    var lookedUpOnMain: Bool { lock.withLock { onMain } }

    var lookup: @Sendable (String) -> Bool {
        { [self] language in
            lock.withLock {
                count += 1
                if Thread.isMainThread { onMain = true }
                return installed.contains(language)
            }
        }
    }
}

@MainActor
final class FakeSynthesizer: SpeechSynthesizing {
    var spoken: [(text: String, language: String)] = []
    var rates: [Float] = []
    var stopCount = 0
    private var finishers: [@MainActor () -> Void] = []

    func speak(_ text: String, language: String, rate: Float, onFinish: @escaping @MainActor () -> Void) {
        spoken.append((text, language))
        rates.append(rate)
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
    let voices = FakeVoices()
    let chinese = SimplifiedChinese(dictionary: FakeDictionary(words: []))

    @Test func aConversationSpeaksSlowerOnceSlowerIsOnAndNormalAfterUndo() async throws {
        let speaker = Speaker(synthesizer: synthesizer, hasVoice: voices.lookup)
        let session = ConversationSession(model: FakeTutorModel([TutorTurn(line: "a")]), store: try VocabularyStore.inMemory(),
                                          language: chinese, errors: .test)
        speaker.toggle("a", id: "c", in: chinese, rate: session.speechRate)
        session.run(.slower)
        speaker.toggle("a", id: "c2", in: chinese, rate: session.speechRate)
        await session.undo(session.done[0])
        speaker.toggle("a", id: "c3", in: chinese, rate: session.speechRate)
        #expect(synthesizer.rates == [1, 0.6, 1])
    }

    @Test func speaksInTheLearningLanguagesVoice() {
        let speaker = Speaker(synthesizer: synthesizer, hasVoice: voices.lookup)
        speaker.toggle("天气", id: "a", in: chinese)
        #expect(synthesizer.spoken.map(\.text) == ["天气"])
        #expect(synthesizer.spoken.map(\.language) == [chinese.speechLanguage])
        #expect(speaker.speakingID == "a")
    }

    @Test func tappingTheSpeakingItemStopsIt() {
        let speaker = Speaker(synthesizer: synthesizer, hasVoice: voices.lookup)
        speaker.toggle("天气", id: "a", in: chinese)
        speaker.toggle("天气", id: "a", in: chinese)
        #expect(speaker.speakingID == nil)
        #expect(synthesizer.spoken.count == 1)
    }

    @Test func startingAnotherReplacesTheFirst() {
        let speaker = Speaker(synthesizer: synthesizer, hasVoice: voices.lookup)
        speaker.toggle("天气", id: "a", in: chinese)
        speaker.toggle("很好", id: "b", in: chinese)
        #expect(speaker.speakingID == "b")
        #expect(synthesizer.spoken.map(\.text) == ["天气", "很好"])
        synthesizer.finishLast()
        #expect(speaker.speakingID == nil)
    }

    @Test func finishingClearsTheSpeakingItem() {
        let speaker = Speaker(synthesizer: synthesizer, hasVoice: voices.lookup)
        speaker.toggle("天气", id: "a", in: chinese)
        synthesizer.finishLast()
        #expect(speaker.speakingID == nil)
    }

    @Test func stopEndsSpeech() {
        let speaker = Speaker(synthesizer: synthesizer, hasVoice: voices.lookup)
        speaker.toggle("天气", id: "a", in: chinese)
        let before = synthesizer.stopCount
        speaker.stop()
        #expect(speaker.speakingID == nil)
        #expect(synthesizer.stopCount == before + 1)
    }

    @Test func withoutAVoiceNothingSpeaks() async {
        voices.voices = []
        let speaker = Speaker(synthesizer: synthesizer, hasVoice: voices.lookup)
        _ = speaker.canSpeak(chinese)
        await speaker.settled()
        #expect(!speaker.canSpeak(chinese))
        speaker.toggle("天气", id: "a", in: chinese)
        #expect(synthesizer.spoken.isEmpty)
        #expect(speaker.speakingID == nil)
    }

    @Test func chineseUsesMainlandVoice() {
        #expect(chinese.speechLanguage == "zh-CN")
    }

    @Test func looksUpTheVoiceOncePerLanguageNotPerAsk() async {
        let speaker = Speaker(synthesizer: synthesizer, hasVoice: voices.lookup)
        for _ in 0..<100 { _ = speaker.canSpeak(chinese) }
        await speaker.settled()
        for _ in 0..<100 { _ = speaker.canSpeak(chinese) }
        #expect(voices.lookups == 1)
    }

    /// Looking a voice up can block (it once hung the app at launch until the watchdog killed it): never on main.
    @Test func theVoiceIsLookedUpOffTheMainThread() async {
        let speaker = Speaker(synthesizer: synthesizer, hasVoice: voices.lookup)
        _ = speaker.canSpeak(chinese)
        await speaker.settled()
        #expect(voices.lookups == 1)
        #expect(!voices.lookedUpOnMain)
    }

    @Test func untilTheLookupAnswersSpeakingStaysOnThenFollowsTheAnswer() async {
        voices.voices = []
        let speaker = Speaker(synthesizer: synthesizer, hasVoice: voices.lookup)
        #expect(speaker.canSpeak(chinese))
        await speaker.settled()
        #expect(!speaker.canSpeak(chinese))
    }

    @Test func looksAgainWhenVoicesChangeOrTheAppComesBackFromAnotherApp() async {
        let center = NotificationCenter()
        let speaker = Speaker(synthesizer: synthesizer, hasVoice: voices.lookup, notifications: center)
        _ = speaker.canSpeak(chinese)
        await speaker.settled()
        #expect(speaker.canSpeak(chinese))
        voices.voices = []
        center.post(name: Speaker.voicesChanged, object: nil)
        _ = speaker.canSpeak(chinese)
        await speaker.settled()
        #expect(!speaker.canSpeak(chinese))
        voices.voices = ["zh-CN"]
        center.post(name: Speaker.appWillResignActive, object: nil)
        center.post(name: Speaker.appBecameActive, object: nil)
        _ = speaker.canSpeak(chinese)
        await speaker.settled()
        #expect(speaker.canSpeak(chinese))
        #expect(voices.lookups == 3)
    }

    @Test func becomingActiveAtLaunchDoesNotLookAgain() async {
        let center = NotificationCenter()
        let speaker = Speaker(synthesizer: synthesizer, hasVoice: voices.lookup, notifications: center)
        _ = speaker.canSpeak(chinese)
        await speaker.settled()
        center.post(name: Speaker.appBecameActive, object: nil)
        _ = speaker.canSpeak(chinese)
        await speaker.settled()
        #expect(voices.lookups == 1)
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
        let speaker = Speaker(synthesizer: synthesizer, hasVoice: voices.lookup, notifications: center)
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
        let speaker = Speaker(synthesizer: synthesizer, hasVoice: voices.lookup, notifications: center)
        center.post(name: Speaker.interrupted, object: nil, userInfo: interruption(1))
        speaker.toggle("天气", id: "a", in: chinese)
        center.post(name: Speaker.interrupted, object: nil, userInfo: interruption(0, resume: true))
        #expect(speaker.speakingID == "a")
    }

    /// Speech is asked for at the voice's normal pace: no speech source sets an utterance's rate, pitch or volume, except
    /// the one multiple a caller passes (013's "slower"), which is 1 for every other caller.
    @Test func speechSourcesDoNotOverrideRatePitchOrVolume() throws {
        let speechFiles: Set = ["Speaker.swift", "SystemSpeechSynthesizer.swift", "SpeakButton.swift"]
        // Any assignment to these properties, and any of AVFoundation's rate constants.
        let assignment = try Regex(#"\.(rate|pitchMultiplier|volume)\s*="#)
        let rateConstant = try Regex(#"AVSpeechUtterance(Maximum|Minimum|Default)SpeechRate"#)
        var seen: Set<String> = []
        let hits = try SourceScan.hits { name, source in
            guard speechFiles.contains(name) else { return [] }
            seen.insert(name)
            let allowed = "utterance.rate = AVSpeechUtteranceDefaultSpeechRate * rate"
            return [assignment, rateConstant].flatMap { source.replacing(allowed, with: "").matches(of: $0).map { String($0.0) } }
        }
        #expect(seen == speechFiles, "the scan reached the speech sources")
        #expect(hits.isEmpty, "no pace, pitch or volume override: \(hits)")
    }
}
