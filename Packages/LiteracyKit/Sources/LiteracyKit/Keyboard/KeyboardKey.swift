/// One key of the keyboard (004-keyboard-translate-and-capture FR-003).
public enum KeyboardKey: Hashable, Sendable {
    /// A letter, lowercase; shift decides what is typed.
    case letter(Character)
    /// A number or symbol key.
    case symbol(String)
    case space, `return`, delete, shift, nextKeyboard
    /// Switches to the page.
    case page(KeyboardLayout.Page)

    /// Delete and shift act the moment the finger lands; every other key when it lifts (FR-031).
    public var actsOnLanding: Bool { self == .delete || self == .shift }
}
