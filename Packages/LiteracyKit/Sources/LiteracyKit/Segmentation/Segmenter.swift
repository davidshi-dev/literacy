import Foundation
import NaturalLanguage

public struct WordToken: Hashable, Sendable {
    public let text: String
    public let readings: [Reading]

    public init(text: String, readings: [Reading]) {
        self.text = text
        self.readings = readings
    }
}

/// Splits Chinese text into dictionary words: system tokenizer first, dictionary fallback for
/// tokens it has no entry for, and user corrections (merge/split).
public struct Segmenter: Sendable {
    private let dictionary: MemoizedDictionary
    private static let maxWordLength = 8

    public init(dictionary: DictionaryLookup) {
        self.dictionary = MemoizedDictionary(dictionary)
    }

    /// Chinese words only (punctuation, digits and Latin dropped), in order.
    public func words(in text: String) -> [WordToken] {
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = text
        tokenizer.setLanguage(.simplifiedChinese)
        return tokenizer.tokens(for: text.startIndex..<text.endIndex)
            .flatMap { hanRuns(in: text[$0]) }
            .flatMap(resplit)
    }

    /// Keeps a token the dictionary knows; otherwise greedy longest match, falling back to
    /// single characters.
    func resplit(_ token: String) -> [WordToken] {
        if dictionary.contains(token) || token.count == 1 { return tokens([token]) }
        let chars = Array(token)
        var result: [String] = []
        var start = 0
        while start < chars.count {
            let longest = min(Self.maxWordLength, chars.count - start)
            let length = (1...longest).reversed().first { length in
                length == 1 || dictionary.contains(String(chars[start..<start + length]))
            }!
            result.append(String(chars[start..<start + length]))
            start += length
        }
        return tokens(result)
    }

    /// Tokens for the given words with dictionary readings attached.
    public func tokens(_ words: [String]) -> [WordToken] {
        words.map { WordToken(text: $0, readings: dictionary.readings(for: $0)) }
    }

    /// Joins the token at `index` with the next one. No-op at the last index.
    public func merge(_ tokens: [WordToken], at index: Int) -> [WordToken] {
        guard tokens.indices.contains(index), tokens.indices.contains(index + 1) else { return tokens }
        var result = tokens
        result.replaceSubrange(index...index + 1, with: self.tokens([tokens[index].text + tokens[index + 1].text]))
        return result
    }

    /// Breaks the token at `index` into single characters.
    public func split(_ tokens: [WordToken], at index: Int) -> [WordToken] {
        guard tokens.indices.contains(index) else { return tokens }
        var result = tokens
        result.replaceSubrange(index...index, with: self.tokens(tokens[index].text.map(String.init)))
        return result
    }

    private func hanRuns(in token: Substring) -> [String] {
        token.split(whereSeparator: { !Han.isAllHan(String($0)) }).map(String.init)
    }
}

/// Each text is looked up once (001-screenshot-translate-and-capture FR-066): the dictionary is read-only, so answers
/// are kept for the segmenter's lifetime, which covers every passage of a capture.
private final class MemoizedDictionary: @unchecked Sendable {
    private let dictionary: DictionaryLookup
    private let lock = NSLock()
    private var known: [String: Bool] = [:]
    private var readingsByText: [String: [Reading]] = [:]

    init(_ dictionary: DictionaryLookup) { self.dictionary = dictionary }

    func contains(_ text: String) -> Bool {
        if let cached = lock.withLock({ known[text] }) { return cached }
        let result = dictionary.contains(text)
        lock.withLock { known[text] = result }
        return result
    }

    func readings(for text: String) -> [Reading] {
        if let cached = lock.withLock({ readingsByText[text] }) { return cached }
        let result = dictionary.readings(for: text)
        lock.withLock { readingsByText[text] = result }
        return result
    }
}
