import Foundation

/// What the field asks for at the start of a sentence: the host's capitalization setting. The text
/// itself is never read (004-keyboard-translate-and-capture FR-024).
public enum KeyboardCapitalization: Sendable {
    case none, words, sentences, allCharacters
}

/// The shift key as on the system keyboard (FR-034): one tap shifts the next letter, a double tap turns
/// caps lock on, a tap turns it off, and the keyboard starts shifted when the field asks for capitals.
public struct ShiftState: Equatable, Sendable {
    public enum Mode: Equatable, Sendable { case off, shifted, capsLock }

    /// Two taps this close (seconds) are a double tap.
    public static let doubleTapWindow: TimeInterval = 0.35

    public private(set) var mode = Mode.off
    private var lastTap: TimeInterval?

    public init() {}

    public var isOn: Bool { mode != .off }

    public mutating func tap(at time: TimeInterval) {
        switch mode {
        case .off:
            mode = .shifted
        case .shifted:
            mode = lastTap.map { time - $0 <= Self.doubleTapWindow } == true ? .capsLock : .off
        case .capsLock:
            mode = .off
        }
        lastTap = time
    }

    /// A letter was typed: a single shift is used up.
    public mutating func typedLetter() {
        lastTap = nil
        if mode == .shifted { mode = .off }
    }

    /// The keyboard appears for a field.
    public mutating func start(for capitalization: KeyboardCapitalization) {
        lastTap = nil
        mode = switch capitalization {
        case .none: .off
        case .words, .sentences: .shifted
        case .allCharacters: .capsLock
        }
    }
}
