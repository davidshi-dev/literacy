import Foundation
import LiteracyKit
import Translation
import os

/// Diagnoses where translation latency comes from (model load, session setup, or per call).
/// Run from Setup in Debug mode.
enum TranslationBenchmark {
    /// Runs, logs, and saves the result to telemetry so `tools/pull_telemetry.sh` gets it.
    static func runAndRecord() async -> String {
        let result = await run()
        Logger(subsystem: "com.davidshi.literacy", category: "benchmark").notice("\(result, privacy: .public)")
        TelemetryWriter.app.record(TelemetryBenchmark(lines: result.components(separatedBy: "\n"),
                                                      appVersion: AppVersion.current))
        return result
    }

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

        // Per-call overhead vs per-length cost: 10 lines as a batch vs as one joined request.
        let many = ["今天天气很好", "我想喝咖啡", "这家餐厅的小笼包特别好吃", "他们正在讨论人工智能的发展",
                    "明天早上八点开会", "请把门关上", "地铁站在哪里？", "这个多少钱", "我下个月去上海出差",
                    "谢谢你的帮助"]
        let session = TranslationSession(installedSource: zh, target: en)
        var start = clock.now
        do {
            let responses = try await session.translations(from: many.map { .init(sourceText: $0) })
            lines.append("batch of 10: \(format(clock.now - start)) (\(responses.count) results)")
        } catch { lines.append("batch failed: \(error.localizedDescription)") }
        start = clock.now
        do {
            let joined = try await session.translate(many.joined(separator: "\n")).targetText
            let count = joined.split(separator: "\n", omittingEmptySubsequences: true).count
            lines.append("joined 10 lines: \(format(clock.now - start)) (\(count) lines back)")
            lines.append("joined output: " + joined.replacingOccurrences(of: "\n", with: " ⏎ "))
        } catch { lines.append("joined failed: \(error.localizedDescription)") }

        // Do concurrent sessions overlap, or queue on one engine?
        for parallel in [2, 3] {
            start = clock.now
            let chunks = stride(from: 0, to: many.count, by: (many.count + parallel - 1) / parallel)
                .map { Array(many[$0..<min($0 + (many.count + parallel - 1) / parallel, many.count)]) }
            let counts = await withTaskGroup(of: Int.self) { group in
                for chunk in chunks {
                    group.addTask {
                        let s = TranslationSession(installedSource: zh, target: en)
                        return (try? await s.translations(from: chunk.map { .init(sourceText: $0) }).count) ?? 0
                    }
                }
                return await group.reduce(0, +)
            }
            lines.append("\(parallel) sessions in parallel: \(format(clock.now - start)) (\(counts) results)")
        }
        return lines.joined(separator: "\n")
    }

    private static func format(_ d: Duration) -> String {
        let ms = Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15
        return "\(Int(ms)) ms"
    }
}
