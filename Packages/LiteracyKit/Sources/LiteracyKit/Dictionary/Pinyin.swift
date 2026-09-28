import Foundation

public enum Pinyin {
    /// Search form of pinyin: toneless, lowercase ASCII letters only, ü → u.
    /// "Tiān qì" → "tianqi", "nǚ" → "nu", "tian1 qi4" → "tianqi".
    public static func plain(_ pinyin: String) -> String {
        let folded = pinyin.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        return String(folded.unicodeScalars.filter { ("a"..."z").contains($0) }.map(Character.init))
    }
}
