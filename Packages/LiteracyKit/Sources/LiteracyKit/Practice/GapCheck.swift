/// Fill the gap (011 Story 10): right when the typed text is the word, ignoring spacing. Not language-specific.
public enum GapCheck {
    public static func isRight(typed: String, word: String) -> Bool {
        func squeezed(_ text: String) -> String { String(text.filter { !$0.isWhitespace }) }
        return !word.isEmpty && squeezed(typed) == squeezed(word)
    }
}
