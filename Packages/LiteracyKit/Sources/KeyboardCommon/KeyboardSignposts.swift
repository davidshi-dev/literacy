import os

/// Signposts for the typing-feel measurements (004-keyboard-translate-and-capture SC-012, SC-014),
/// read in Instruments on the keyboard process (D21). Intervals: `TouchToRedraw` (a finger lands to
/// the next frame), `AppearToTouchable` (`viewWillAppear` to the keys on screen) and
/// `PauseToSuggestion` (the typing pause ends to the suggestions published).
public enum KeyboardSignposts {
    public static let signposter = OSSignposter(subsystem: "com.davidshi.literacy.keyboard", category: "typing")
}
