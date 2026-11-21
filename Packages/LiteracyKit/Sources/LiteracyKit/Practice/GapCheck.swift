/// Fill the gap: the answer is right if the typed text is the word, with spacing ignored. It is not language-specific.
public enum GapCheck {
    public static func isRight(typed: String, word: String) -> Bool {
        func squeezed(_ text: String) -> String { String(text.filter { !$0.isWhitespace }) }
        return !word.isEmpty && squeezed(typed) == squeezed(word)
    }
}
