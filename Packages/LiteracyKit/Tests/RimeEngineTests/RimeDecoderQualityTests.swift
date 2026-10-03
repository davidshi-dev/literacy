import Foundation
import Testing
@testable import RimeEngine

/// SC-016 (004-keyboard-translate-and-capture): sentences typed as unspaced pinyin land in the top 3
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

    private func rate(_ name: String, top: Int) async throws -> (rate: Double, misses: [String]) {
        let user = FileManager.default.temporaryDirectory.appendingPathComponent("rime-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        let decoder = try RimeDecoder.bundled(userDataDir: user)
        let rows = try rows(name)
        var misses: [String] = []
        for (letters, expected) in rows {
            let state = await decoder.type(letters)
            let found = state.candidates.prefix(top).contains { $0.text == expected }
            if !found {
                let rank = state.candidates.firstIndex { $0.text == expected }.map { "rank \($0 + 1)" } ?? "absent"
                misses.append("\(letters) → \(expected) (\(rank); got \(state.candidates.prefix(top).map(\.text).joined(separator: " ")))")
            }
            await decoder.reset()
        }
        return (Double(rows.count - misses.count) / Double(rows.count), misses)
    }

    @Test func sentencesAreInTheTopThree() async throws {
        let (rate, misses) = try await rate("sentences", top: 3)
        print("SC-016 sentences top 3: \(Int((rate * 100).rounded()))% (\(misses.count) misses)\n" + misses.joined(separator: "\n"))
        #expect(rate >= 0.8)
    }

    @Test func wordsAreInTheTopFive() async throws {
        let (rate, misses) = try await rate("words", top: 5)
        print("SC-016 words top 5: \(Int((rate * 100).rounded()))% (\(misses.count) misses)\n" + misses.joined(separator: "\n"))
        #expect(rate >= 0.95)
    }
}
}
