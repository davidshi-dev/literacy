import CoreGraphics
import Foundation
import ImageIO
@testable import LiteracyKit

/// Replays pulled word reports against the current recognition, picture filter and word splitting
/// (research R7). Mac only: it lives in the test target, never in the app.
struct Backtest {
    enum Status: String, Codable, Sendable {
        /// The mistake no longer happens.
        case pass
        /// It still happens.
        case fail
        /// No expected answer is recorded (reading/meaning).
        case open
        /// Not text with only a crop: there's no screen to judge the size rule against.
        case cropOnly
    }

    struct Case {
        let id: UUID
        let report: WordReport
        let image: CGImage?
    }

    struct Result {
        let id: UUID
        let mistake: WordReport.Mistake
        let status: Status
        let expected: String
        let actual: String
        /// Passed in the previous run, fails now.
        let regression: Bool
    }

    let recognizer: TextRecognizing
    let language: any LearningLanguage

    /// Every word report in `folder` (`<id>.json` with `<id>.png`), oldest first. Other files, such
    /// as bug reports and the results file, are skipped.
    static func cases(in folder: URL) throws -> [Case] {
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        let decoder = JSONDecoder.iso8601
        return files
            .filter { $0.pathExtension == "json" }
            .compactMap { try? decoder.decode(FeedbackReport.self, from: Data(contentsOf: $0)) }
            .filter { $0.kind == .word }
            .sorted { $0.createdAt < $1.createdAt }
            .compactMap { report in
                report.word.map { Case(id: report.id, report: $0, image: image(folder.appending(path: "\(report.id.uuidString).png"))) }
            }
    }

    func run(_ cases: [Case], previous: [UUID: Status]) async throws -> [Result] {
        var results: [Result] = []
        for c in cases {
            var (status, expected, actual) = try await replay(c)
            // The verdict is the passage's, which holds each picked word; the result names them.
            expected += " (words: \(c.report.words.joined(separator: ", ")))"
            results.append(Result(id: c.id, mistake: c.report.mistake, status: status, expected: expected, actual: actual,
                                  regression: previous[c.id] == .pass && status == .fail))
        }
        return results
    }

    private func replay(_ c: Case) async throws -> (Status, expected: String, actual: String) {
        let report = c.report
        switch report.mistake {
        case .notText:
            guard report.source == .capture, let image = c.image else {
                // No full screen: judge the kept numbers by the filter's own rules; its neighbour rule can't be checked.
                guard let n = report.numbers else { return (.cropOnly, "not text", "") }
                let rejected = PictureFilter(minimumConfidence: language.minimumRecognitionConfidence)
                    .rejection(confidence: n.confidence, relativeHeight: n.relativeHeight, characters: n.characters,
                               hasNeighbour: false)
                return (rejected == nil ? .fail : .pass, "rejected by confidence or size (neighbour rule not checked)",
                        rejected.map { "rejected: \($0.rawValue)" } ?? "kept")
            }
            let kept = try await keptTexts(in: image)
            let target = Self.normalized(report.passageText)
            return (kept.contains(target) ? .fail : .pass, "no kept passage \(target)", kept.joined(separator: " | "))
        case .misread:
            guard let image = c.image else { return (.open, report.correctedText ?? "", "no image") }
            let expected = Self.normalized(report.correctedText ?? "")
            let kept = try await keptTexts(in: image)
            return (kept.contains { $0.contains(expected) } ? .pass : .fail, expected, kept.joined(separator: " | "))
        case .split:
            let expected = report.correctedSplit ?? []
            let actual = language.segmenter.words(in: report.passageText).map(\.text)
            return (actual == expected ? .pass : .fail, expected.joined(separator: " "), actual.joined(separator: " "))
        case .meaning:
            return (.open, report.note ?? "", "")
        }
    }

    private func keptTexts(in image: CGImage) async throws -> [String] {
        let first = try await recognizer.passages(in: image)
        return await recognizer.rereading(first, in: image).filter(\.isKept).map { Self.normalized($0.text) }
    }

    static func normalized(_ s: String) -> String { s.filter { !$0.isWhitespace } }

    static func image(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// The last run's status per case; empty when there was none.
    static func load(_ url: URL) -> [UUID: Status] {
        guard let data = try? Data(contentsOf: url),
              let raw = try? JSONDecoder().decode([String: Status].self, from: data) else { return [:] }
        return Dictionary(uniqueKeysWithValues: raw.compactMap { key, value in UUID(uuidString: key).map { ($0, value) } })
    }

    static func save(_ results: [UUID: Status], to url: URL) throws {
        let raw = Dictionary(uniqueKeysWithValues: results.map { ($0.uuidString, $1) })
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(raw).write(to: url, options: .atomic)
    }
}

extension TextRecognizing {
    /// `passages` with every change the re-read made applied, in the same order.
    func rereading(_ passages: [Passage], in image: CGImage) async -> [Passage] {
        var changed: [Passage.ID: Passage] = [:]
        await reread(passages, in: image) { result in
            if let passage = result.changed { changed[passage.id] = passage }
        }
        return passages.map { changed[$0.id] ?? $0 }
    }
}
