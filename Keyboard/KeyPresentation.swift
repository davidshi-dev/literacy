import KeyboardCommon
import LiteracyKit
import SwiftUI

/// What the keys look like while fingers are on them (FR-031, FR-033): each key's pressed colour and
/// the preview bubbles. Each lives in its own small observable that only that key, or the bubble
/// layer, reads, so a press redraws nothing else. The wiring from `KeyboardInput`'s callbacks is all
/// there is.
@MainActor
final class KeyPresentation {
    let popup = PopupState()
    private var looks: [KeyboardKey: PressHold] = [:]
    private let input: KeyboardInput

    init(input: KeyboardInput, feedback: KeyFeedback) {
        self.input = input
        input.onPress = { [unowned self] key in
            feedback.tap()
            look(of: key).press()
            if let text = bubbleText(of: key), let frame = input.frames[key] {
                popup.show(PressedKey(id: key, text: text, frame: frame))
            }
        }
        input.onRelease = { [unowned self] key in
            look(of: key).release { [popup] in popup.hide(key) }
        }
        input.onRepeat = { feedback.tap() }
    }

    func look(of key: KeyboardKey) -> PressHold {
        if let look = looks[key] { return look }
        let look = PressHold()
        looks[key] = look
        return look
    }

    private func bubbleText(of key: KeyboardKey) -> String? {
        switch key {
        case .letter(let letter): input.shift == .off ? String(letter) : String(letter).uppercased()
        case .symbol(let symbol): symbol
        default: nil
        }
    }
}

/// The bubbles on show, read only by the bubble layer.
@MainActor @Observable
final class PopupState {
    private(set) var bubbles: [PressedKey] = []

    func show(_ bubble: PressedKey) {
        bubbles.removeAll { $0.id == bubble.id }
        bubbles.append(bubble)
    }

    func hide(_ key: KeyboardKey) {
        bubbles.removeAll { $0.id == key }
    }
}

/// A pressed letter and where it is in the key grid, for the bubble drawn over it.
struct PressedKey: Identifiable, Equatable {
    let id: KeyboardKey
    let text: String
    let frame: CGRect
}

/// A key's pressed look, kept for a moment after a quick tap so it is always seen, as on the
/// system keyboard.
@MainActor @Observable
final class PressHold {
    private(set) var on = false
    @ObservationIgnored private var token = 0
    @ObservationIgnored private var since = Date.distantPast

    func press() {
        on = true
        token += 1
        since = .now
    }

    /// Calls `done` once the pressed look has shown long enough, unless the key is pressed again.
    func release(done: @escaping () -> Void = {}) {
        let mine = token
        let wait = max(0, 0.08 - Date.now.timeIntervalSince(since))
        guard wait > 0 else {
            on = false
            return done()
        }
        Task {
            try? await Task.sleep(for: .seconds(wait))
            guard token == mine else { return }
            on = false
            done()
        }
    }
}
