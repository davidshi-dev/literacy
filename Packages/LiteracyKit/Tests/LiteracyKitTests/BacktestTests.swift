import CoreGraphics
import Foundation
import Testing
@testable import LiteracyKit

/// Replay word reports and catch mistakes that come back (R7).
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
             correctedSplit: [String]? = nil, source: WordReport.Source = .capture, image: CGImage? = nil,
             words: [String]? = nil, numbers: PassageRecord? = nil) throws -> UUID {
        var report = FeedbackReport(kind: .word, description: "d", expected: nil, screen: "Word sheet", appVersion: "t",
                                    telemetry: nil)
        report.word = WordReport(mistake: mistake, words: words ?? [passage], passageText: passage, split: split,
                                 correctedText: correctedText, correctedSplit: correctedSplit, numbers: numbers,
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

    /// A To Learn not-text case with kept numbers is judged by the filter's confidence and size rules.
    @Test func aToLearnNotTextCaseIsJudgedOnItsKeptNumbers() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        func record(_ confidence: Float, _ height: Double) -> PassageRecord {
            PassageRecord(confidence: confidence, relativeHeight: height, characters: 1, kept: true, reason: nil)
        }
        let rejected = try add(.notText, "淘", source: .toLearn, numbers: record(0.5, 1))
        let kept = try add(.notText, "淘", source: .toLearn, numbers: record(1, 1))
        let results = try await backtest.run(try Backtest.cases(in: folder), previous: [:])
        #expect(status(results, rejected) == .pass)
        #expect(status(results, kept) == .fail)
        #expect(results.first { $0.id == kept }?.expected.contains("neighbour rule not checked") == true)
    }

    /// A report with several picked words is one case whose result names each of them; its verdict is the passage's.
    @Test func aReportWithSeveralPickedWordsIsOneCaseNamingEachWord() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let id = try add(.split, "一个", split: ["一", "个"], correctedSplit: ["一个"], words: ["一", "个"])
        let cases = try Backtest.cases(in: folder)
        let results = try await backtest.run(cases, previous: [:])

        #expect(cases.count == 1 && results.count == 1)
        #expect(status(results, id) == .fail)
        #expect(results[0].expected.contains("一") && results[0].expected.contains("个") && results[0].expected.contains("words: 一, 个"))
    }

    /// A report filed before words could be picked (one `word`) is still one case with the same verdict.
    @Test func anOldShapeReportIsStillOneCase() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let id = try add(.split, "一个", split: ["一个"], correctedSplit: ["一", "个"])
        let url = folder.appending(path: "\(id.uuidString).json")
        var text = try String(contentsOf: url, encoding: .utf8)
        text = text.replacingOccurrences(of: #""words" : [\#n      "一个"\#n    ]"#, with: #""word" : "一个""#)
        #expect(text.contains(#""word" : "一个""#))
        try text.write(to: url, atomically: true, encoding: .utf8)

        let cases = try Backtest.cases(in: folder)
        #expect(cases.count == 1 && cases[0].report.words == ["一个"])
        #expect(status(try await backtest.run(cases, previous: [:]), id) == .pass)
    }

    /// A replay runs the re-read a capture runs, so a misread it fixes passes.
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

    // The real run over pulled reports. Reports stay in the gitignored
    // backlog/inbox/; `BACKTEST_INBOX` points elsewhere, e.g. from a worktree to the main
    // checkout's inbox.
    static var inbox: URL {
        if let path = ProcessInfo.processInfo.environment["BACKTEST_INBOX"] { return URL(filePath: path) }
        return URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "backlog/inbox")
    }

    static var pulledCases: [Backtest.Case] { (try? Backtest.cases(in: inbox)) ?? [] }

    @Test(.enabled(if: !pulledCases.isEmpty || ReportDownload.fromEnvironment().0 != nil,
                   "no word reports in backlog/inbox/ and no LITERACY_API_URL with LITERACY_OWNER_KEY to download them"))
    func runsEveryPulledReport() async throws {
        // First copy what the server has and this Mac lacks; without the server, replay what is there and say why.
        let (download, missing) = ReportDownload.fromEnvironment()
        if let download {
            let outcome = await download.copyMissing(into: Self.inbox)
            print("Backtest: copied \(outcome.copied.count) new word report(s) from the server"
                  + (outcome.problem.map { "; replaying the copied ones only: \($0)" } ?? ""))
        } else if let missing {
            print("Backtest: not downloading (\(missing)); replaying the word reports already in the inbox")
        }
        let cases = Self.pulledCases
        let chinese = try SimplifiedChinese.bundled()
        let backtest = Backtest(recognizer: VisionTextRecognizer(language: chinese, native: Locale.Language(identifier: "en")),
                                language: chinese)
        let resultsURL = Self.inbox.appending(path: "backtest-results.json")
        let previous = Backtest.load(resultsURL)
        let start = ContinuousClock.now
        let results = try await backtest.run(cases, previous: previous)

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
