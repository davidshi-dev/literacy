import CoreGraphics
import Foundation
import Testing
@testable import LiteracyKit

/// 008-recognition-quality US4: replay word reports and catch mistakes that come back (FR-019–FR-021, R7).
struct BacktestTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "backtest-\(UUID().uuidString)")
    let chinese = SimplifiedChinese(dictionary: FakeDictionary(words: ["一个", "一", "个", "今天", "天气", "很", "好"]))
    var backtest: Backtest {
        Backtest(recognizer: VisionTextRecognizer(language: chinese, native: Locale.Language(identifier: "en")),
                 language: chinese)
    }

    /// Files `word` as a pulled report with `image`, returning its id.
    @discardableResult
    func add(_ mistake: WordReport.Mistake, _ passage: String, split: [String] = [], correctedText: String? = nil,
             correctedSplit: [String]? = nil, source: WordReport.Source = .capture, image: CGImage? = nil) throws -> UUID {
        var report = FeedbackReport(kind: .word, description: "d", expected: nil, screen: "Word sheet", appVersion: "t",
                                    telemetry: nil)
        report.word = WordReport(mistake: mistake, word: passage, passageText: passage, split: split,
                                 correctedText: correctedText, correctedSplit: correctedSplit,
                                 languagePairID: "zh-Hans>en", source: source)
        try FeedbackStore(folder: folder).add(report, attachment: image.flatMap(Crop.png))
        return report.id
    }

    let screen = { (line: String) in
        TextImage.render([(line, CGPoint(x: 40, y: 100)), ("商品详情", CGPoint(x: 40, y: 220)),
                          ("限时抢购 全场五折", CGPoint(x: 40, y: 340))])
    }

    func status(_ results: [Backtest.Result], _ id: UUID) -> Backtest.Status? {
        results.first { $0.id == id }?.status
    }

    @Test func replaysEachKindAsResearchR7Says() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let logo = TextImage.render([("今天天气很好，我们去公园散步吧", CGPoint(x: 40, y: 100)),
                                     ("限时抢购 全场五折", CGPoint(x: 40, y: 220)), ("商品详情", CGPoint(x: 40, y: 340))],
                                    logos: [("淘", CGRect(x: 80, y: 700, width: 300, height: 300))])
        let notText = try add(.notText, "淘", image: logo)
        let fixedMisread = try add(.misread, "今天大气很好", correctedText: "今天天气很好", image: screen("今天天气很好"))
        let stillMisread = try add(.misread, "今天大气很好", correctedText: "今天天气很好", image: screen("今天大气很好"))
        let goodSplit = try add(.split, "一个", split: ["一个"], correctedSplit: ["一", "个"])
        let badSplit = try add(.split, "一个", split: ["一", "个"], correctedSplit: ["一个"])
        let cropOnly = try add(.notText, "淘", source: .toLearn, image: logo)
        let meaning = try add(.meaning, "天气")

        let cases = try Backtest.cases(in: folder)
        #expect(cases.count == 7)
        let results = try await backtest.run(cases, previous: [:])

        #expect(status(results, notText) == .pass)
        #expect(status(results, fixedMisread) == .pass)
        #expect(status(results, stillMisread) == .fail)
        #expect(status(results, goodSplit) == .pass)
        #expect(status(results, badSplit) == .fail)
        #expect(status(results, cropOnly) == .cropOnly)
        #expect(status(results, meaning) == .open)
        #expect(results.allSatisfy { !$0.regression })
    }

    /// FR-020: a replay runs the re-read a capture runs, so a misread it fixes passes.
    @Test func aReplayIncludesTheReread() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let id = try add(.misread, "今天大气很好", correctedText: "今天天气很好", image: screen("今天大气很好"))
        let recognizer = RereadingRecognizer(result: [Passage(text: "今天大气很好", boundingBox: .zero)],
                                             corrected: "今天天气很好")

        let results = try await Backtest(recognizer: recognizer, language: chinese)
            .run(try Backtest.cases(in: folder), previous: [:])

        #expect(status(results, id) == .pass)
    }

    @Test func aCaseThatPassedBeforeAndFailsNowIsARegression() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let id = try add(.misread, "今天大气很好", correctedText: "今天天气很好", image: screen("今天大气很好"))

        let results = try await backtest.run(try Backtest.cases(in: folder), previous: [id: .pass])

        #expect(results.first?.regression == true)
    }

    @Test func resultsRoundTripAndSkipOtherReports() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FeedbackStore(folder: folder).add(FeedbackReport(kind: .bug, description: "bug", expected: nil, screen: "s",
                                                             appVersion: "t", telemetry: nil), attachment: nil)
        let id = try add(.meaning, "天气")
        #expect(try Backtest.cases(in: folder).map(\.id) == [id])

        let url = folder.appending(path: "backtest-results.json")
        try Backtest.save([id: .pass], to: url)
        #expect(Backtest.load(url) == [id: .pass])
        #expect(Backtest.load(folder.appending(path: "missing.json")).isEmpty)
    }

    // The real run over pulled reports (FR-020, FR-021). Reports stay in the gitignored
    // backlog/inbox/ (FR-022); `BACKTEST_INBOX` points elsewhere, e.g. from a worktree to the main
    // checkout's inbox.
    static var inbox: URL {
        if let path = ProcessInfo.processInfo.environment["BACKTEST_INBOX"] { return URL(filePath: path) }
        return URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "backlog/inbox")
    }

    static var pulledCases: [Backtest.Case] { (try? Backtest.cases(in: inbox)) ?? [] }

    @Test(.enabled(if: !pulledCases.isEmpty, "no word reports in backlog/inbox/ (run tools/pull_feedback.sh)"))
    func runsEveryPulledReport() async throws {
        let chinese = try SimplifiedChinese.bundled()
        let backtest = Backtest(recognizer: VisionTextRecognizer(language: chinese, native: Locale.Language(identifier: "en")),
                                language: chinese)
        let resultsURL = Self.inbox.appending(path: "backtest-results.json")
        let previous = Backtest.load(resultsURL)
        let start = ContinuousClock.now
        let results = try await backtest.run(Self.pulledCases, previous: previous)

        for mistake in WordReport.Mistake.allCases {
            let group = results.filter { $0.mistake == mistake }
            guard !group.isEmpty else { continue }
            let counts = Dictionary(grouping: group, by: \.status).mapValues(\.count)
            print("Backtest \(mistake.rawValue): \(counts.map { "\($0.key.rawValue) \($0.value)" }.sorted().joined(separator: ", "))")
            for r in group where r.status == .fail {
                print("  \(r.regression ? "REGRESSION" : "fail") \(r.id.uuidString.prefix(8)): expected \(r.expected) · got \(r.actual)")
            }
        }
        print("Backtest: \(results.count) cases in \(ContinuousClock.now - start)")

        // A case that ever passed stays "pass" in the file, so a mistake that comes back keeps
        // failing the run until it is fixed again.
        var recorded = previous
        for r in results where !(previous[r.id] == .pass && r.status == .fail) { recorded[r.id] = r.status }
        try Backtest.save(recorded, to: resultsURL)
        let regressions = results.filter(\.regression).map { $0.id.uuidString.prefix(8) }
        #expect(regressions.isEmpty, "regressions: \(regressions)")
    }
}
