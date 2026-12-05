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

        /// The part gives neither a meaning nor a hint at the sound: the main breakdown hides it (a meaning part with no gloss counts too).
        public var isShapeOnly: Bool { role == .shape || (role == .meaning && gloss == nil) }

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

extension CharacterBreakdown {
    /// The line that links the parts to the character: "氵 water + 可 (kě, sound) → 河 hé, river". A meaning part
    /// gives its listed gloss, a sound part its reading; a shape-only part is left out. Built from the listed
    /// data only (no model), so it names no meaning the table does not list. With no part to name it is just the result.
    public func line(for character: String, reading: String?, meaning: String?) -> String {
        let built = parts.compactMap { part -> String? in
            switch part.role {
            case .meaning: part.gloss.map { "\(part.part) \($0)" }
            case .sound: "\(part.part) (\([part.reading, "sound"].compactMap { $0 }.joined(separator: ", ")))"
            case .shape: nil
            }
        }.joined(separator: " + ")
        let result = [[character, reading].compactMap { $0 }.joined(separator: " "), meaning].compactMap { $0 }.joined(separator: ", ")
        return built.isEmpty ? result : "\(built) → \(result)"
    }
}
