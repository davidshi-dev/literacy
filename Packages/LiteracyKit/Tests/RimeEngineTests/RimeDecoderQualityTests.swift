import Foundation
import Testing
@testable import RimeEngine

/// Sentences typed as unspaced pinyin land in the top 3
/// for at least 80%, and words in the top 5 for at least 95%.
extension RimeSuites {
@Suite struct Quality {
    private func rows(_ name: String) throws -> [(letters: String, expected: String)] {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "tsv", subdirectory: "Fixtures"))
        return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map {
            let parts = $0.split(separator: "\t")
            return (String(parts[0]), String(parts[1]))
        }
    }

    private func rate(_ name: String, top: Int) throws -> (rate: Double, misses: [String]) {
        let user = FileManager.default.temporaryDirectory.appendingPathComponent("rime-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        let decoder = try RimeDecoder.bundled(userDataDir: user)
        let rows = try rows(name)
        var misses: [String] = []
        for (letters, expected) in rows {
            let state = decoder.type(letters)
            let found = state.candidates.prefix(top).contains { $0.text == expected }
            if !found {
                let rank = state.candidates.firstIndex { $0.text == expected }.map { "rank \($0 + 1)" } ?? "absent"
                misses.append("\(letters) → \(expected) (\(rank); got \(state.candidates.prefix(top).map(\.text).joined(separator: " ")))")
            }
            decoder.reset()
        }
        return (Double(rows.count - misses.count) / Double(rows.count), misses)
    }

    @Test func sentencesAreInTheTopThree() throws {
        let (rate, misses) = try rate("sentences", top: 3)
        print("Sentences top 3: \(Int((rate * 100).rounded()))% (\(misses.count) misses)\n" + misses.joined(separator: "\n"))
        #expect(rate >= 0.8)
    }

    @Test func wordsAreInTheTopFive() throws {
        let (rate, misses) = try rate("words", top: 5)
        print("Words top 5: \(Int((rate * 100).rounded()))% (\(misses.count) misses)\n" + misses.joined(separator: "\n"))
        #expect(rate >= 0.95)
    }
    /// 喝水 is in jieba's word list but not in CC-CEDICT, which only has 喝 and 水: the keyboard offers it all the same.
    @Test func aWordOnlyJiebaHasIsOffered() throws {
        let user = FileManager.default.temporaryDirectory.appendingPathComponent("rime-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        let decoder = try RimeDecoder.bundled(userDataDir: user)
        let top = decoder.type("heshui").candidates.prefix(5).map(\.text)
        #expect(top.contains("喝水"), "got \(top)")
    }

    /// Everyday phrases, held out from tuning, are first for 70% and in the top 3 for 87%.
    @Test func conversationalPhrasesAreFirstAndInTheTopThree() throws {
        let (first, firstMisses) = try rate("phrases", top: 1)
        let (three, threeMisses) = try rate("phrases", top: 3)
        print("Phrases top 1: \(Int((first * 100).rounded()))%, top 3: \(Int((three * 100).rounded()))%\n"
            + firstMisses.joined(separator: "\n"))
        #expect(three >= 0.87)
        #expect(first >= 0.7)
        #expect(threeMisses.count <= firstMisses.count)
    }
}
}
