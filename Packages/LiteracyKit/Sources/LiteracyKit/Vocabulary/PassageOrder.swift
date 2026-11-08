import Foundation

/// The words of one sentence, ready to pick from in a word report.
public enum PassageOrder {
    /// `words` in the order they first appear in `text`, each once. A word not found in `text` goes last, in its
    /// given order.
    public static func words(_ words: [String], in text: String) -> [String] {
        var seen = Set<String>()
        let unique = words.filter { seen.insert($0).inserted }
        return unique.enumerated().sorted { a, b in
            let (pa, pb) = (text.range(of: a.element)?.lowerBound, text.range(of: b.element)?.lowerBound)
            switch (pa, pb) {
            case let (x?, y?): return x != y ? x < y : a.offset < b.offset
            case (nil, nil): return a.offset < b.offset
            case (_?, nil): return true
            case (nil, _?): return false
            }
        }.map(\.element)
    }
}

extension WordReport {
    /// What the server takes for the picked words (`server/src/reportLimits.ts`: `pickedItems`, `pickedUnits`, `word`),
    /// counted in UTF-16 units.
    public static let maxPickedWords = 100
    public static let maxPickedUnits = 1000
    public static let maxWordUnits = 100

    /// Whether `word` may join the picked words without the report going over what the server takes.
    public static func canPick(_ word: String, among picked: [String]) -> Bool {
        word.utf16.count <= maxWordUnits && picked.count < maxPickedWords
            && picked.reduce(word.utf16.count) { $0 + $1.utf16.count } <= maxPickedUnits
    }
}
