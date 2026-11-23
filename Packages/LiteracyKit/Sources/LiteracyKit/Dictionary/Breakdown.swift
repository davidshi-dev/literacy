import Foundation

/// A character split into the parts it is built from (022 Story 1; the build is tools/build_characters.py).
public struct CharacterBreakdown: Sendable, Equatable, Decodable {
    /// Where the parts sit: cjk-decomp's across, down, surround and within, or `other` (its repeats and locks).
    public enum Layout: String, Sendable, Decodable { case leftRight = "left-right", topBottom = "top-bottom", enclosing, other }

    public struct Part: Sendable, Equatable, Decodable {
        /// What the part gives the character: a hint at its `sound` (the part's reading has the character's final),
        /// its `meaning` (the part's first dictionary gloss), or only its `shape`.
        public enum Role: String, Sendable, Decodable { case sound, meaning, shape }

        /// The part as drawn in the character (a radical form such as ⺮).
        public let part: String
        /// The character a radical form stands for (竹); nil when `part` is itself that character.
        public let equivalent: String?
        public let role: Role
        /// The part's reading, for `sound`.
        public let reading: String?
        /// The part's gloss, for `meaning`.
        public let gloss: String?

        /// What the part is, for the role and for finding words: the character a radical form stands for, else the part.
        public var identity: String { equivalent ?? part }

        public init(part: String, equivalent: String? = nil, role: Role, reading: String? = nil, gloss: String? = nil) {
            self.part = part
            self.equivalent = equivalent
            self.role = role
            self.reading = reading
            self.gloss = gloss
        }
    }

    public let layout: Layout
    /// In order: left to right, or top to bottom.
    public let parts: [Part]

    public init(layout: Layout, parts: [Part]) {
        self.layout = layout
        self.parts = parts
    }
}

/// A part in the ranked list of the most common ones ("All parts"; the build ranks them over the first 5,000 words).
public struct CommonPart: Sendable, Equatable {
    /// The part as the table keys it: `CharacterBreakdown.Part.identity`.
    public let part: String
    /// Its first dictionary gloss; nil for a part with none (shape only).
    public let meaning: String?
    public let rank: Int
    /// Characters built from it, most common first.
    public let examples: [String]

    public init(part: String, meaning: String?, rank: Int, examples: [String]) {
        self.part = part
        self.meaning = meaning
        self.rank = rank
        self.examples = examples
    }
}

extension CharacterBreakdown {
    /// The line that links the parts to the character: "氵 water + 可 (kě, sound) → 河 hé, river". A meaning part
    /// gives its listed gloss, a sound part its reading, a shape-only part just itself. Built from the listed
    /// data only (no model), so it names no meaning the table does not list.
    public func line(for character: String, reading: String?, meaning: String?) -> String {
        let built = parts.map { part -> String in
            switch part.role {
            case .meaning: return [part.part, part.gloss].compactMap { $0 }.joined(separator: " ")
            case .sound: return "\(part.part) (\([part.reading, "sound"].compactMap { $0 }.joined(separator: ", ")))"
            case .shape: return part.part
            }
        }.joined(separator: " + ")
        let result = [character, reading].compactMap { $0 }.joined(separator: " ")
        return "\(built) → " + [result, meaning].compactMap { $0 }.joined(separator: ", ")
    }
}
