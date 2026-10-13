import Foundation

public enum Pinyin {
    /// Search form of pinyin: toneless, lowercase ASCII letters only, ü → u.
    /// "Tiān qì" → "tianqi", "nǚ" → "nu", "tian1 qi4" → "tianqi".
    public static func plain(_ pinyin: String) -> String {
        let folded = pinyin.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        return String(folded.unicodeScalars.filter { ("a"..."z").contains($0) }.map(Character.init))
    }

    /// Pinyin for a passage from its segmented `words` (in order): each word's first reading with
    /// syllables joined ("tiānqì"), words separated by spaces. Text between words (Latin, digits)
    /// is kept as is; punctuation attaches to the preceding word. A word without a reading is
    /// kept as its characters. "你好，世界！" → "nǐhǎo， shìjiè！".
    public static func sentence(_ text: String, words: [WordToken]) -> String {
        var parts: [String] = []
        func appendGap(_ gap: Substring) {
            let trimmed = gap.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { return }
            if !parts.isEmpty, trimmed.unicodeScalars.allSatisfy(CharacterSet.punctuationCharacters.union(.symbols).contains) {
                parts[parts.count - 1] += trimmed
            } else {
                parts.append(trimmed)
            }
        }
        var cursor = text.startIndex
        for word in words {
            guard let range = text.range(of: word.text, range: cursor..<text.endIndex) else { continue }
            appendGap(text[cursor..<range.lowerBound])
            parts.append(word.readings.first.map { $0.pinyin.replacingOccurrences(of: " ", with: "") } ?? word.text)
            cursor = range.upperBound
        }
        appendGap(text[cursor...])
        return parts.joined(separator: " ")
    }
}

/// Whether a typed reading matches a word's reading, and which syllables of the closest one it got wrong.
public struct ReadingCheck: Equatable, Sendable {
    public let isRight: Bool
    /// The reading that matched, else the closest one; nil when the word has no readings.
    public let reading: Reading?
    /// Positions of the syllables of `reading` that the typed text didn't match (all after the first wrong one).
    public let wrongSyllables: [Int]
}

extension Pinyin {
    /// Checks `typed` against every reading of a word (research R3). Tones are marks or digits 1-5 (5 and a
    /// missing digit are neutral), `v`, `u:` and `ü` are the same, and case and spaces are ignored.
    public static func check(_ typed: String, against readings: [Reading]) -> ReadingCheck {
        let tokens = typedTokens(typed)
        var best: ReadingCheck?
        for reading in readings {
            let wrong = mismatches(tokens, against: syllables(of: reading.pinyin))
            if best == nil || wrong.count < best!.wrongSyllables.count {
                best = ReadingCheck(isRight: wrong.isEmpty, reading: reading, wrongSyllables: wrong)
            }
            if wrong.isEmpty { break }
        }
        return best ?? ReadingCheck(isRight: false, reading: nil, wrongSyllables: [])
    }

    private enum Token: Equatable {
        case letter(Character)
        case mark(Int)
        case digit(Int)
    }

    private struct Syllable {
        var letters: [Character]
        var tone: Int
    }

    private static func typedTokens(_ text: String) -> [Token] {
        var tokens: [Token] = []
        let scalars = Array(text.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars)
        var i = 0
        while i < scalars.count {
            let scalar = scalars[i]
            i += 1
            switch scalar.value {
            case 0x61...0x7A:
                if scalar == "u", i < scalars.count, scalars[i] == ":" || scalars[i].value == 0x308 {
                    tokens.append(.letter("v"))
                    i += 1
                } else {
                    tokens.append(.letter(Character(scalar)))
                }
            case 0x304: tokens.append(.mark(1))
            case 0x301: tokens.append(.mark(2))
            case 0x30C: tokens.append(.mark(3))
            case 0x300: tokens.append(.mark(4))
            case 0x31...0x35: tokens.append(.digit(Int(scalar.value) - 0x30))
            default: continue
            }
        }
        return tokens
    }

    /// A dictionary reading's syllables: letters with ü as `v`, and the tone (5 when unmarked).
    private static func syllables(of pinyin: String) -> [Syllable] {
        pinyin.split(separator: " ").compactMap { word in
            var letters: [Character] = []
            var tone = 5
            for token in typedTokens(String(word)) {
                switch token {
                case .letter(let c): letters.append(c)
                case .mark(let t), .digit(let t): tone = t
                }
            }
            return letters.isEmpty ? nil : Syllable(letters: letters, tone: tone)
        }
    }

    /// Positions of expected syllables the typed tokens don't spell, each with its tone.
    private static func mismatches(_ tokens: [Token], against expected: [Syllable]) -> [Int] {
        var position = 0
        for (index, syllable) in expected.enumerated() {
            var tone = 5
            for letter in syllable.letters {
                while position < tokens.count, case .mark(let t) = tokens[position] {
                    tone = t
                    position += 1
                }
                guard position < tokens.count, tokens[position] == .letter(letter) else { return Array(index..<expected.count) }
                position += 1
            }
            while position < tokens.count, case .mark(let t) = tokens[position] {
                tone = t
                position += 1
            }
            if position < tokens.count, case .digit(let t) = tokens[position] {
                tone = t
                position += 1
            }
            if tone != syllable.tone { return Array([index] + wrongAfter(index, tokens, position, expected)) }
        }
        return position == tokens.count ? [] : [expected.count - 1]
    }

    /// After a syllable with the wrong tone the rest is still checked, so every wrong syllable is marked.
    private static func wrongAfter(_ index: Int, _ tokens: [Token], _ position: Int, _ expected: [Syllable]) -> [Int] {
        let rest = Array(expected.dropFirst(index + 1))
        return mismatches(Array(tokens.dropFirst(position)), against: rest).map { $0 + index + 1 }
    }
}
