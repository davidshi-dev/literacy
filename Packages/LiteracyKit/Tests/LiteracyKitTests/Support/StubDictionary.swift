import Foundation
@testable import LiteracyKit

/// A dictionary built from the tables a test gives it; the rest stays empty.
/// - `order`: the learning order (`order[i]` has rank i + 1); each word has one reading unless in `unreadable`.
/// - `levelTable`: word levels; a word absent from it is beyond the list.
/// - `common`: common words, which carry their own readings.
struct StubDictionary: DictionaryLookup {
    var order: [String] = []
    var unreadable: Set<String> = []
    var levelTable: [String: Int] = [:]
    var themeTable: [String: [String]] = [:]
    var common: [WordToken] = []

    func readings(for simplified: String) -> [Reading] {
        if let token = common.first(where: { $0.text == simplified }) { return token.readings }
        return order.contains(simplified) && !unreadable.contains(simplified)
            ? [Reading(pinyin: "p", pinyinPlain: "p", definitions: ["d"])] : []
    }
    func contains(_ simplified: String) -> Bool { order.contains(simplified) || common.contains { $0.text == simplified } }
    func words(meaning: String, limit: Int) -> [WordToken] { [] }
    func commonWords(limit: Int, excluding: Set<String>) -> [WordToken] {
        Array(common.filter { !excluding.contains($0.text) }.prefix(limit))
    }
    func orderedWords(after rank: Int, limit: Int) -> [(rank: Int, word: String)] {
        order.indices.dropFirst(rank).prefix(limit).map { (rank: $0 + 1, word: order[$0]) }
    }
    var themeNames: [String] { Array(Set(themeTable.values.flatMap { $0 })).sorted() }
    func themes(for words: [String]) -> [String: [String]] { words.reduce(into: [:]) { $0[$1] = themeTable[$1] } }
    func levels(for words: [String]) -> [String: Int] { Dictionary(uniqueKeysWithValues: words.compactMap { word in levelTable[word].map { (word, $0) } }) }
}
