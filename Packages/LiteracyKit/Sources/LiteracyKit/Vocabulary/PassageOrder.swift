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
