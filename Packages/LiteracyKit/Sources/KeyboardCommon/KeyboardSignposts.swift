import os

/// Signposts for the typing-feel measurements,
/// read in Instruments on the keyboard process (D21). Intervals: `TouchToRedraw` (a finger lands to
/// the next frame), `AppearToTouchable` (`viewWillAppear` to the keys on screen) and
/// `PauseToSuggestion` (the typing pause ends to the suggestions published).
public enum KeyboardSignposts {
    public static let signposter = OSSignposter(subsystem: "com.davidshi.literacy.keyboard", category: "typing")
}
