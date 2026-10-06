import Testing
@testable import KeyboardCommon
@testable import LiteracyKit

/// 004-keyboard-translate-and-capture FR-003: the numbers and symbols pages.
struct KeyboardLayoutTests {
    @Test func numbersPageMatchesTheSystemKeyboard() {
        #expect(KeyboardLayout.Page.numbers.rows == ["1234567890", "-/:;()$&@\"", ".,?!'"])
        #expect(KeyboardLayout.Page.numbers.switchKey == .symbols)
    }

    @Test func symbolsPageMatchesTheSystemKeyboard() {
        #expect(KeyboardLayout.Page.symbols.rows == ["[]{}#%^*+=", "_\\|~<>€£¥•", ".,?!'"])
        #expect(KeyboardLayout.Page.symbols.switchKey == .numbers)
    }

    @Test func switchKeysAndLabelsMoveBetweenPages() {
        #expect(KeyboardLayout.Page.numbers.switchKeyLabel == "#+=")
        #expect(KeyboardLayout.Page.symbols.switchKeyLabel == "123")
        #expect(KeyboardLayout.Page.letters.bottomKeyLabel == "123")
        #expect(KeyboardLayout.Page.numbers.bottomKeyLabel == "ABC")
        #expect(KeyboardLayout.Page.symbols.bottomKeyLabel == "ABC")
        #expect(KeyboardLayout.Page.letters.bottomKeyTarget == .numbers)
        #expect(KeyboardLayout.Page.numbers.bottomKeyTarget == .letters)
        #expect(KeyboardLayout.Page.symbols.bottomKeyTarget == .letters)
    }
}
