import CoreGraphics
import Foundation
import Observation

/// Turns fingers on the key area into typing (004-keyboard-translate-and-capture FR-030–FR-035): which
/// key each finger is on (`KeyHitTester`), shift, the page, held delete, and what `KeyboardSession`
/// is told. The touch surface only passes the touches in and draws what the callbacks say.
@MainActor @Observable
public final class KeyboardInput {
    public private(set) var page = KeyboardLayout.Page.letters
    public private(set) var shift = ShiftState.Mode.off
    /// Whether the globe key shows: the system asks for a way to the next keyboard.
    public var showsNextKeyboardKey = false

    /// A finger came onto the key, on landing or by sliding: show it pressed, give feedback.
    @ObservationIgnored public var onPress: (KeyboardKey) -> Void = { _ in }
    /// A finger left the key: show it released.
    @ObservationIgnored public var onRelease: (KeyboardKey) -> Void = { _ in }
    /// Held delete repeated once more: give feedback.
    @ObservationIgnored public var onRepeat: () -> Void = {}

    /// The key frames last given to `update`.
    @ObservationIgnored public private(set) var frames: [KeyboardKey: CGRect] = [:]
    @ObservationIgnored private var tester = KeyHitTester(keys: [], bounds: .zero)
    @ObservationIgnored private var shiftState = ShiftState()
    @ObservationIgnored private var repeating: [Int: Task<Void, Never>] = [:]
    @ObservationIgnored private let session: KeyboardSession
    @ObservationIgnored private let apply: (KeyboardSession.HostEdit) -> Void
    @ObservationIgnored private let nextKeyboard: () -> Void
    @ObservationIgnored private let now: () -> TimeInterval

    public init(session: KeyboardSession, apply: @escaping (KeyboardSession.HostEdit) -> Void,
                nextKeyboard: @escaping () -> Void, now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.session = session
        self.apply = apply
        self.nextKeyboard = nextKeyboard
        self.now = now
    }

    /// The key frames of the page on show, in the same space as the touches.
    public func update(frames: [KeyboardKey: CGRect], bounds: CGRect) {
        self.frames = frames
        tester.update(keys: frames.map { KeyHitTester.Key(key: $0.key, frame: $0.value) }, bounds: bounds)
    }

    /// The keyboard appears for a field: letters page, nothing composed, shifted as the field asks.
    public func reset(for capitalization: KeyboardCapitalization) {
        for touch in Array(repeating.keys) { stopRepeating(touch) }
        page = .letters
        shiftState.start(for: capitalization)
        shift = shiftState.mode
        session.reset()
    }

    // MARK: Touches

    public func touchBegan(_ touch: Int, at point: CGPoint) { handle(tester.began(touch, at: point)) }
    public func touchMoved(_ touch: Int, to point: CGPoint) { handle(tester.moved(touch, to: point)) }
    public func touchEnded(_ touch: Int, at point: CGPoint) { handle(tester.ended(touch, at: point)) }
    public func touchCancelled(_ touch: Int) { handle(tester.cancelled(touch)) }

    private func handle(_ events: [KeyHitTester.Event]) {
        for event in events {
            switch event {
            case .press(_, let key): onPress(key)
            case .release(let touch, let key):
                if key == .delete { stopRepeating(touch) }
                onRelease(key)
            case .enter(let touch, let key): enter(key, touch: touch)
            }
        }
    }

    private func enter(_ key: KeyboardKey, touch: Int) {
        switch key {
        case .letter(let letter):
            let text = String(letter)
            session.type(shiftState.isOn ? text.uppercased() : text)
            shiftState.typedLetter()
            shift = shiftState.mode
        case .symbol(let symbol): session.symbol(symbol).forEach(apply)
        case .space: if let edit = session.space() { apply(edit) }
        case .return: apply(session.returnKey())
        case .delete:
            if let edit = session.backspace() { apply(edit) }
            if tester.isHeld(touch) { startRepeating(touch) }
        case .shift:
            shiftState.tap(at: now())
            shift = shiftState.mode
        case .nextKeyboard: nextKeyboard()
        case .page(let page): self.page = page
        }
    }

    // MARK: Held delete

    private func startRepeating(_ touch: Int) {
        repeating[touch] = Task { [weak self] in
            var count = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: DeleteRepeat.delay(beforeRepeat: count))
                guard !Task.isCancelled, let self else { return }
                onRepeat()
                if let edit = session.backspace() { apply(edit) }
                count += 1
            }
        }
    }

    private func stopRepeating(_ touch: Int) {
        repeating.removeValue(forKey: touch)?.cancel()
    }
}
