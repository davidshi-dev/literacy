import CoreGraphics
import Foundation

/// Shared text as passages (002-viewing-capture FR-017, research R8): one per line; a line over
/// `longPassage` characters is split after each sentence ending; lines with no learning-language
/// text are dropped, as the recognizer drops them. Passages have no position.
public enum TextPassages {
    static let longPassage = 200
    private static let sentenceEndings: Set<Character> = ["。", "！", "？", "；", ".", "!", "?", ";"]

    public static func split(_ text: String, language: any LearningLanguage) -> [Passage] {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .flatMap { $0.count > longPassage ? sentences(of: $0) : [$0] }
            .filter { !$0.isEmpty && language.containsLearnableText($0) }
            .map { Passage(text: $0, boundingBox: .zero) }
    }

    private static func sentences(of line: String) -> [String] {
        var result: [String] = []
        var current = ""
        for character in line {
            current.append(character)
            if sentenceEndings.contains(character) {
                result.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            }
        }
        if !current.isEmpty { result.append(current.trimmingCharacters(in: .whitespaces)) }
        return result
    }
}
