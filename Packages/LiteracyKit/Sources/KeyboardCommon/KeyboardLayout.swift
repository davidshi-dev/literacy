/// The keyboard's pages and the keys that switch between them, as on the system keyboard
/// (004-keyboard-translate-and-capture FR-003).
public enum KeyboardLayout {
    public enum Page: Sendable {
        case letters, numbers, symbols

        /// The key rows of the numbers and symbols pages; the last row sits between the page-switch
        /// key and delete. Empty for letters.
        public var rows: [String] {
            switch self {
            case .letters: []
            case .numbers: ["1234567890", "-/:;()$&@\"", ".,?!'"]
            case .symbols: ["[]{}#%^*+=", "_\\|~<>€£¥•", ".,?!'"]
            }
        }

        /// The page the key at the left of the last row opens (numbers ⇄ symbols).
        public var switchKey: Page { self == .numbers ? .symbols : .numbers }
        public var switchKeyLabel: String { self == .numbers ? "#+=" : "123" }

        /// The key at the left of the bottom row: `123` from the letters, `ABC` from the others.
        public var bottomKeyLabel: String { self == .letters ? "123" : "ABC" }
        public var bottomKeyTarget: Page { self == .letters ? .numbers : .letters }
    }
}
