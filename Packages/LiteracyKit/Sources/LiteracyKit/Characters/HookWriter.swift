import Foundation
import NaturalLanguage

/// What `HookWriter` gives the screen.
public enum HookOutcome: Sendable, Equatable {
    case hook(String)
    /// No hook the user can trust: the field offers "Write your own".
    case writeYourOwn
}

/// Writes a character's memory hook (022 Story 2): one or two sentences in the native language linking its parts to
/// its meaning and sound. A hook is cleaned, then checked against the breakdown; a hook that fails is written once
/// more, and a second failure, a refusal or a missing model gives `.writeYourOwn`. Storing hooks and keeping edits
/// is the store's job, not this type's.
public struct HookWriter: Sendable {
    private let generator: any TextGenerating
    private let language: any LearningLanguage

    public init(generator: any TextGenerating, language: any LearningLanguage) {
        self.generator = generator
        self.language = language
    }

    /// Runs off the main actor for any caller. `meaning` and `reading` are the character's own, if known.
    @concurrent
    public func write(character: String, breakdown: CharacterBreakdown, meaning: String?, reading: String?,
                      native: Locale.Language) async throws -> HookOutcome {
        let instructions = Self.instructions(language: language, native: native)
        var prompt = Self.prompt(character: character, breakdown: breakdown, meaning: meaning, reading: reading)
        for attempt in 1...2 {
            switch try await generator.generate(instructions: instructions, prompt: prompt) {
            case .refused, .unavailable:
                return .writeYourOwn
            case .text(let raw):
                let hook = Self.clean(raw)
                guard let problem = Self.problem(with: hook, character: character, breakdown: breakdown, language: language, native: native) else {
                    return .hook(hook)
                }
                if attempt == 1 { prompt += "\nYour last hook was rejected: \(problem). Write another." }
            }
        }
        return .writeYourOwn
    }

    // MARK: Prompt

    static func instructions(language: any LearningLanguage, native: Locale.Language) -> String {
        let name = Locale(identifier: "en").localizedString(forLanguageCode: native.minimalIdentifier) ?? "English"
        return """
        You write memory hooks for learners of \(language.writingSystemName). Write one or two short sentences in \(name), \
        plain text, no lists or markup, linking the character's parts to its meaning and sound. Name every part that \
        has a meaning by its character, with one of the meanings you are given, never another meaning, and never \
        refer to a part only by its position.
        """
    }

    static func prompt(character: String, breakdown: CharacterBreakdown, meaning: String?, reading: String?) -> String {
        var lines = ["Character: \(character)"]
        if let reading { lines.append("Sound: \(reading)") }
        if let meaning { lines.append("Meaning: \(meaning)") }
        lines.append("Parts, \(breakdown.layout.rawValue):")
        for part in breakdown.parts {
            switch part.role {
            case .meaning: lines.append("- \(part.part) means \"\(part.gloss ?? "")\"")
            case .sound: lines.append("- \(part.part) hints the sound \(part.reading ?? "")")
            case .shape: lines.append("- \(part.part) is a shape with no meaning to use")
            }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: Clean and check

    /// Markdown marks and list or quote prefixes removed, whitespace collapsed.
    static func clean(_ raw: String) -> String {
        var text = raw.replacingOccurrences(of: #"(?m)^\s*(?:[-*•>]|#+|\d+[.)])\s+"#, with: "", options: .regularExpression)
        text.removeAll { "*_`#".contains($0) }
        text = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Why the hook is rejected, or nil. Everything is derived from the breakdown:
    /// - every part with a listed meaning must be named by its character together with one of its listed meanings
    ///   (a part named only by position, "the left part", can't be checked, so it fails); a part with no listed
    ///   meaning (sound or shape) may be named or not;
    /// - at most two sentences;
    /// - in the native language: a letter of the learning language's script that is neither the character nor one of
    ///   its parts is a mix (unless the native language uses that script too).
    static func problem(with hook: String, character: String, breakdown: CharacterBreakdown,
                        language: any LearningLanguage, native: Locale.Language) -> String? {
        if hook.isEmpty { return "it was empty" }
        let hookWords = Self.lemmas(of: hook)
        for part in breakdown.parts {
            guard let gloss = part.gloss else { continue }
            if !hook.contains(part.part) { return "it doesn't name \(part.part) by its character" }
            let meanings = gloss.split(whereSeparator: { ",;".contains($0) }).map { Self.lemmas(of: String($0)).subtracting(["to", "a", "an", "the"]) }
            if !meanings.contains(where: { !$0.isEmpty && $0.isSubset(of: hookWords) }) {
                return "\(part.part) means \"\(gloss)\", and the hook names no such meaning for it"
            }
        }
        let sentences = hook.split(omittingEmptySubsequences: true, whereSeparator: { ".!?。！？".contains($0) })
        if sentences.count > 2 { return "it has more than two sentences" }
        if native.languageCode != language.locale.languageCode {
            let allowed = Set(([character] + breakdown.parts.map(\.part)).flatMap { $0 })
            if hook.contains(where: { $0.unicodeScalars.contains(where: language.isWritten) && !allowed.contains($0) }) {
                return "it mixes in \(language.writingSystemName) other than the character and its parts"
            }
        }
        return nil
    }

    /// The lowercase base forms of the words in `text` ("dying" and "die" agree). Falls back to the word itself.
    static func lemmas(of text: String) -> Set<String> {
        let tagger = NLTagger(tagSchemes: [.lemma])
        tagger.string = text
        var found: Set<String> = []
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lemma,
                             options: [.omitPunctuation, .omitWhitespace]) { tag, range in
            found.insert((tag?.rawValue ?? String(text[range])).lowercased())
            found.insert(text[range].lowercased())
            return true
        }
        return found
    }
}
