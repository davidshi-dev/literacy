#if DEBUG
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
/// - `-uitest-fresh-setup`: forgets that setup was completed, so the first-run screen shows.
///
/// - `-uitest-no-collect`: collection is skipped, so a flow can time the view on its own.
/// - `-uitest-collect-delay <ms>`: collection starts that long after the passages are shown.
/// - `-uitest-seed <n>`: an empty To Learn list is filled with n words, each with a sighting, before the first screen.
/// - `-uitest-reread changes`: the second read changes the first kept passage (its text reversed).
/// - `-uitest-intent translate-screen`: the debug capture (`LITERACY_DEBUG_CAPTURE`) is handed to the
///   Translate Screen intent's `perform`, as the Shortcut does, instead of straight to the router.
/// - `-uitest-probes`: one-point elements report the longest main-thread stall and how many passages the stand-in
///   translator was asked for (`UITestProbes.swift`).
/// - `-uitest-server recording | offline`: telemetry goes to a stand-in server that records each request in
///   `Documents/UITestServer/` or holds it, with a server identity the simulator build otherwise lacks (`UITestServer.swift`).
/// - `-uitest-store unreadable`: the To Learn list can't be opened at launch, until Retry; the file on disk is untouched.
///
/// Each stand-in sits behind the same protocol the system implementation does, so the screens, the
/// pipeline and the collection run exactly as on a phone (docs/testing.md).
enum UITestProfile {
    /// Applied once at launch, before the first screen.
    static func applyLaunchArguments() {
        if let identity = serverIdentity { InstallIdentity.main = identity }
        if ProcessInfo.processInfo.arguments.contains("-uitest-fresh-setup") {
            UserDefaults.standard.removeObject(forKey: "setupComplete")
        }
    }

    private static func isSet(_ flag: String) -> Bool { ProcessInfo.processInfo.arguments.contains(flag) }

    static var collectionGate: CollectionGate {
        if isSet("-uitest-no-collect") { return .skip }
        let delay = UserDefaults.standard.integer(forKey: "uitest-collect-delay")
        return delay > 0 ? .delay(.milliseconds(delay)) : .open
    }

    static var seedCount: Int { UserDefaults.standard.integer(forKey: "uitest-seed") }

    static func recognizing(language: any LearningLanguage) -> ((any TextRecognizing) -> any TextRecognizing)? {
        guard UserDefaults.standard.string(forKey: "uitest-reread") == "changes" else { return nil }
        return { ChangingRereadRecognizer(base: $0, language: language) }
    }

    static var capturesThroughTheIntent: Bool {
        UserDefaults.standard.string(forKey: "uitest-intent") == "translate-screen"
    }

    /// True once: the first opening of the list fails, Retry succeeds.
    @MainActor static var storeFailsOnce: Bool {
        guard UserDefaults.standard.string(forKey: "uitest-store") == "unreadable", !storeFailed else { return false }
        storeFailed = true
        return true
    }
    @MainActor private static var storeFailed = false

    static var translator: PassageTranslating? {
        UserDefaults.standard.string(forKey: "uitest-translator").flatMap(FakeTranslator.Mode.init(rawValue:))
            .map(FakeTranslator.init)
    }

    /// What setup's language-pack step finds, following `-uitest-translator`: installed → working, missing → missing,
    /// failing → downloaded but broken. Nil when no stand-in translator is chosen.
    static func packCheck(sample: String) -> PackCheck? {
        guard let mode = UserDefaults.standard.string(forKey: "uitest-translator").flatMap(FakeTranslator.Mode.init(rawValue:))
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
        UserDefaults.standard.string(forKey: "uitest-voice").map { FakeSynthesizer(hasVoice: $0 == "present") }
    }
}

/// Translates a passage to `"EN: <text>"` after a short delay, as the engine streams: the screens see
/// the same sequence of arrivals as with Apple Translation.
struct FakeTranslator: PassageTranslating {
    enum Mode: String { case installed, missing, failing }
    struct Failure: Error {}
    let mode: Mode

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
                        Self.passagesRequested.withLock { $0 += 1 }
                        try? await Task.sleep(for: .milliseconds(30))
                        continuation.yield((passage.id, "EN: \(passage.text)"))
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

struct FakeCatalog: TranslationCatalog {
    func supportedLanguages() async -> [Locale.Language] {
        ["en", "fr", "de", "es", "ja", "zh-Hans"].map(Locale.Language.init(identifier:))
    }

    func availability(from source: Locale.Language, to target: Locale.Language) async -> TranslationAvailability {
        .installed
    }
}

/// Speaks nothing; a speech lasts until it is stopped or two seconds pass, so a test can see the
/// "speaking" state and then stop it.
@MainActor
final class FakeSynthesizer: SpeechSynthesizing {
    private let voice: Bool
    private var finish: (@MainActor () -> Void)?
    private var timer: Task<Void, Never>?

    init(hasVoice: Bool) { voice = hasVoice }

    func hasVoice(for language: String) -> Bool { voice }

    func speak(_ text: String, language: String, onFinish: @escaping @MainActor () -> Void) {
        stop()
        finish = onFinish
        timer = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { self?.stop() }
        }
    }

    func stop() {
        timer?.cancel()
        let done = finish
        finish = nil
        done?()
    }
}
#endif
