import UIKit

/// Tactile feedback and the click sound for a key tap (004-keyboard-translate-and-capture FR-027).
/// The haptic needs Full Access; the click follows the system's Keyboard Clicks setting.
@MainActor
final class KeyFeedback {
    private let generator = UIImpactFeedbackGenerator(style: .light)
    /// Set each time the keyboard appears, from the shared settings.
    var haptics: Bool

    init(haptics: Bool) {
        self.haptics = haptics
        generator.prepare()
    }

    func tap() {
        if haptics {
            generator.impactOccurred()
            generator.prepare()
        }
        UIDevice.current.playInputClick()
    }
}

/// Lets `playInputClick` sound while this keyboard is showing.
extension UIInputView: @retroactive UIInputViewAudioFeedback {
    public var enableInputClicksWhenVisible: Bool { true }
}
