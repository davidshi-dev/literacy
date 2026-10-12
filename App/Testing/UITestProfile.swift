#if DEBUG
import Foundation
import LiteracyKit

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
/// Each stand-in sits behind the same protocol the system implementation does, so the screens, the
/// pipeline and the collection run exactly as on a phone (docs/testing.md).
enum UITestProfile {
    /// Applied once at launch, before the first screen.
    static func applyLaunchArguments() {
        if ProcessInfo.processInfo.arguments.contains("-uitest-fresh-setup") {
            UserDefaults.standard.removeObject(forKey: "setupComplete")
        }
    }

    static var translator: PassageTranslating? {
        UserDefaults.standard.string(forKey: "uitest-translator").flatMap(FakeTranslator.Mode.init(rawValue:))
            .map(FakeTranslator.init)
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
