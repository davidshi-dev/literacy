import CoreGraphics
import Testing
@testable import KeyboardCommon

/// The iOS 26+ space above a custom keyboard (research R29): added by the keyboard only on the showing iOS doesn't pad,
/// which iOS starts from its own default height, well below the keyboard's.
struct IOS26KeyboardPaddingTests {
    @Test func aShowingThatStartsFromTheSystemDefaultGetsTheSpace() {
        #expect(IOS26KeyboardPadding.topSpace(firstHeight: 224, keyboardHeight: 249) == IOS26KeyboardPadding.space)
    }

    @Test func aShowingThatStartsAtOrNearTheKeyboardsHeightGetsNone() {
        #expect(IOS26KeyboardPadding.topSpace(firstHeight: 249, keyboardHeight: 249) == 0)
        #expect(IOS26KeyboardPadding.topSpace(firstHeight: 245, keyboardHeight: 249) == 0)
    }

    @Test func aShowingThatStartsAtTheHeightThatAlreadyHadTheSpaceGetsNone() {
        let padded = 249 + IOS26KeyboardPadding.space
        #expect(IOS26KeyboardPadding.topSpace(firstHeight: padded, keyboardHeight: 249) == 0)
    }
}
