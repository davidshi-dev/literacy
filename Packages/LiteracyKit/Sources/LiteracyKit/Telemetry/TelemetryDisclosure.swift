import Foundation

/// What telemetry and a filed report send, in the words the "what is sent" screen shows (007 Story 5).
/// Each item names the fields it covers by their stored names. `TelemetryDisclosureTests` checks that every
/// field the telemetry types carry is named here, so the screen cannot fall behind what is sent.
public enum TelemetryDisclosure {
    public struct Item: Sendable, Equatable {
        /// Stored field names this item covers.
        public let keys: [String]
        public let text: String
    }

    public static let items: [Item] = [
        Item(keys: ["id", "createdAt", "session"],
             text: "When it happened, and anonymous ids for the entry and for this launch of the app."),
        Item(keys: ["installID"],
             text: "A random id for this install of the app. It is not tied to your name, account or device."),
        Item(keys: ["appVersion", "languagePairID", "mode"],
             text: "The app version and build, the language pair (for example zh-Hans>en), and how the capture started: "
                 + "the full screen, the card or a share."),
        Item(keys: ["outcome", "steps", "name", "atMs", "durationMs", "done", "total", "note"],
             text: "How each step of a capture went (reading, re-reading, language pack check, translating, cropping, "
                 + "collecting): its outcome, how long it took, how many items it handled, and a short technical note."),
        Item(keys: ["passageCount", "wordsCollected", "wordsNew", "firstShownMs", "firstTranslationMs", "startupMs"],
             text: "How many passages were found, how many words were collected and how many were new, and how long "
                 + "the first text and the first translation took to appear."),
        Item(keys: ["passages", "confidence", "relativeHeight", "characters", "kept", "reason", "accepted",
                    "rereads", "confidenceBefore", "charactersBefore", "confidenceAfter", "charactersAfter"],
             text: "For each passage, numbers only: how sure the reading was, its relative size, how many characters it "
                 + "had, whether it was kept and why not, and what the second reading changed. Never its text."),
        Item(keys: ["stage", "message"],
             text: "When something goes wrong: the step it happened in and the kind and code of the error, never its description. If the server refuses something we sent, also which one and the reason it gives, which never repeats what was sent."),
        Item(keys: ["lines"],
             text: "Only in Debug mode: the timings of the translation benchmark."),
    ]

    /// One line per declared event, built from its declaration, so a new event or field shows with no other change.
    public static func events(_ declarations: [EventDeclaration]) -> [String] {
        declarations.map { declaration in
            guard !declaration.fields.isEmpty else { return "\(declaration.name): no values." }
            let fields = declaration.fields.sorted { $0.key < $1.key }.map { key, field in
                switch field {
                case .number: "\(key) (a number)"
                case .flag: "\(key) (yes or no)"
                case .choice(let options): "\(key) (one of \(options.joined(separator: ", ")))"
                case .id: "\(key) (an id)"
                }
            }
            return "\(declaration.name): \(fields.joined(separator: "; "))."
        }
    }

    public static let alwaysOn = "Telemetry is always on. It is how problems with reading and translating get found and fixed."

    public static let reports = "A report you file is the one thing that carries more: it includes the capture showing "
        + "when you file it, the translated view, the original screenshot and the text read from it. You see what is "
        + "attached before you save, and nothing else is sent."
}
