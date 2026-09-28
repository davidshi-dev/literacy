#if DEBUG
import Foundation
import Translation

/// Diagnoses where translation latency comes from (model load, session setup, or per call).
/// Debug builds only; run from Setup.
enum TranslationBenchmark {
    static func run() async -> String {
        let zh = Locale.Language(identifier: "zh-Hans"), en = Locale.Language(identifier: "en")
        let text = "今天天气很好，我们去公园散步吧。"
        let clock = ContinuousClock()

        func time(_ label: String, _ session: TranslationSession) async -> String {
            let start = clock.now
            do {
                _ = try await session.translate(text)
                return "\(label) \(format(clock.now - start))"
            } catch {
                return "\(label) failed: \(error.localizedDescription)"
            }
        }

        let first = TranslationSession(installedSource: zh, target: en)
        var lines = [await time("new session, 1st call:", first)]
        lines.append(await time("same session, 2nd call:", first))
        lines.append(await time("another new session:", TranslationSession(installedSource: zh, target: en)))
        if #available(iOS 26.4, *) {
            lines.append(await time("new low-latency session:",
                                    TranslationSession(installedSource: zh, target: en, preferredStrategy: .lowLatency)))
        } else {
            lines.append("low-latency: needs iOS 26.4")
        }
        return lines.joined(separator: "\n")
    }

    private static func format(_ d: Duration) -> String {
        let ms = Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15
        return "\(Int(ms)) ms"
    }
}
#endif
