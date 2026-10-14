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
    /// Checks `typed` against every reading of a word (research R3). Only the letters count: tones, as marks or
    /// digits or left out, are ignored, as are case and spaces, and `v`, `u:` and `ü` are the same.
    public static func check(_ typed: String, against readings: [Reading]) -> ReadingCheck {
        let letters = typedLetters(typed)
        var best: ReadingCheck?
        for reading in readings {
            let wrong = mismatches(letters, against: syllables(of: reading.pinyin))
            if best == nil || wrong.count < best!.wrongSyllables.count {
                best = ReadingCheck(isRight: wrong.isEmpty, reading: reading, wrongSyllables: wrong)
            }
            if wrong.isEmpty { break }
        }
        return best ?? ReadingCheck(isRight: false, reading: nil, wrongSyllables: [])
    }

    /// The letters of `text`, lowercase, with ü as `v` and tone marks, digits, spaces and the rest dropped.
    private static func typedLetters(_ text: String) -> [Character] {
        var letters: [Character] = []
        let scalars = Array(text.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars)
        var i = 0
        while i < scalars.count {
            let scalar = scalars[i]
            i += 1
            guard (0x61...0x7A).contains(scalar.value) else { continue }
            if scalar == "u", i < scalars.count, scalars[i] == ":" || scalars[i].value == 0x308 {
                letters.append("v")
                i += 1
            } else {
                letters.append(Character(scalar))
            }
        }
        return letters
    }

    /// A dictionary reading's syllables as letters (ü as `v`).
    private static func syllables(of pinyin: String) -> [[Character]] {
        pinyin.split(separator: " ").map { typedLetters(String($0)) }.filter { !$0.isEmpty }
    }

    /// Positions of expected syllables the typed letters don't spell: from the first one that differs, or all
    /// after the typed text ends; letters left over mark the last syllable.
    private static func mismatches(_ typed: [Character], against expected: [[Character]]) -> [Int] {
        var position = 0
        for (index, syllable) in expected.enumerated() {
            for letter in syllable {
                guard position < typed.count, typed[position] == letter else { return Array(index..<expected.count) }
                position += 1
            }
        }
        return position == typed.count ? [] : [expected.count - 1]
    }
}
