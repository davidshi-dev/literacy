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
