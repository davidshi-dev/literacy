import CoreGraphics
import Foundation
import Testing
@testable import KeyboardCommon
@testable import LiteracyKit

/// A receiver of keys that keeps what was typed, as a mode does: space, symbols and delete act on the
/// composition when there is one, and on the field when there is not.
@MainActor
final class FakeEntry: KeyEntering {
    private(set) var composition = ""
    func type(_ text: String) { composition += text }
    func space() -> HostEdit? {
        guard !composition.isEmpty else { return .insert(" ") }
        composition += " "
        return nil
    }
    func backspace() -> HostEdit? {
        guard !composition.isEmpty else { return .deleteBackward }
        composition.removeLast()
        return nil
    }
    func returnKey() -> HostEdit {
        defer { composition = "" }
        return .insert(composition.isEmpty ? "\n" : composition)
    }
    func symbol(_ text: String) -> [HostEdit] {
        guard !composition.isEmpty else { return [.insert(text)] }
        composition += text
        return []
    }
    func reset() { composition = "" }
}

/// What the touch surface does with fingers (004-keyboard-translate-and-capture FR-031–FR-035, SC-013).
@MainActor
struct KeyboardInputTests {
    final class Log {
        var edits: [HostEdit] = []
        var pressed: [KeyboardKey] = []
        var released: [KeyboardKey] = []
        var repeats = 0
        var nextKeyboard = 0
        var holds = 0
    }

    let log = Log()
    let session: FakeEntry
    let input: KeyboardInput
    var clock: TimeInterval = 0

    /// q w e r t y in a row, shift and delete beside them, space, return, a page key and a symbol key.
    static let frames: [KeyboardKey: CGRect] = {
        var frames: [KeyboardKey: CGRect] = [:]
        for (index, letter) in "qwerty".enumerated() {
            frames[.letter(letter)] = CGRect(x: 6 + CGFloat(index) * 46, y: 5, width: 40, height: 40)
        }
        frames[.shift] = CGRect(x: 6, y: 56, width: 40, height: 40)
        frames[.delete] = CGRect(x: 254, y: 56, width: 40, height: 40)
        frames[.space] = CGRect(x: 52, y: 107, width: 100, height: 40)
        frames[.return] = CGRect(x: 158, y: 107, width: 100, height: 40)
        frames[.page(.numbers)] = CGRect(x: 6, y: 107, width: 40, height: 40)
        frames[.nextKeyboard] = CGRect(x: 264, y: 107, width: 30, height: 40)
        frames[.symbol("7")] = CGRect(x: 52, y: 56, width: 40, height: 40)
        return frames
    }()

    init() throws {
        session = FakeEntry()
        let log = log
        input = KeyboardInput(session: session, apply: { log.edits.append($0) },
                              nextKeyboard: { log.nextKeyboard += 1 }, holdDuration: .milliseconds(30))
        input.onHoldSpace = { log.holds += 1 }
        input.onPress = { log.pressed.append($0) }
        input.onRelease = { log.released.append($0) }
        input.onRepeat = { log.repeats += 1 }
        input.update(frames: Self.frames, bounds: CGRect(x: 0, y: 0, width: 300, height: 150))
    }

    func centre(_ key: KeyboardKey) -> CGPoint {
        let frame = Self.frames[key]!
        return CGPoint(x: frame.midX, y: frame.midY)
    }

    func tap(_ key: KeyboardKey, touch: Int = 1) {
        input.touchBegan(touch, at: centre(key))
        input.touchEnded(touch, at: centre(key))
    }

    @Test func aLetterIsTypedWhenTheFingerLiftsNotWhenItLands() {
        input.touchBegan(1, at: centre(.letter("q")))
        #expect(session.composition.isEmpty)
        #expect(log.pressed == [.letter("q")])
        input.touchEnded(1, at: centre(.letter("q")))
        #expect(session.composition == "q")
        #expect(log.released == [.letter("q")])
    }

    @Test func slidingToANeighbourTypesTheNeighbour() {
        input.touchBegan(1, at: centre(.letter("q")))
        input.touchMoved(1, to: centre(.letter("w")))
        input.touchEnded(1, at: centre(.letter("w")))
        #expect(session.composition == "w")
        #expect(log.released == [.letter("q"), .letter("w")])
    }

    @Test func aTapInTheGapIsNotLost() {
        input.touchBegan(1, at: CGPoint(x: 48, y: 25))
        input.touchEnded(1, at: CGPoint(x: 48, y: 25))
        #expect(session.composition == "q")
    }

    @Test func overlappingFingersTypeInTheOrderTheyLanded() {
        input.touchBegan(1, at: centre(.letter("q")))
        input.touchBegan(2, at: centre(.letter("w")))
        input.touchEnded(2, at: centre(.letter("w")))
        input.touchEnded(1, at: centre(.letter("q")))
        #expect(session.composition == "qw")
    }

    @Test func aHundredKeysInABurstAreAllTypedInOrder() {
        let letters = Array("qwerty")
        var expected = ""
        for index in 0..<100 {
            let letter = letters[index % letters.count]
            expected.append(letter)
            input.touchBegan(index, at: centre(.letter(letter)))
            if index > 0 {
                let before = letters[(index - 1) % letters.count]
                input.touchEnded(index - 1, at: centre(.letter(before)))
            }
        }
        input.touchEnded(99, at: centre(.letter(letters[99 % letters.count])))
        #expect(session.composition == expected)
    }

    // MARK: Shift

    @Test func shiftActsOnLandingAndCapitalizesTheNextLetterOnly() {
        input.touchBegan(1, at: centre(.shift))
        #expect(input.shift == .shifted)
        input.touchEnded(1, at: centre(.shift))
        tap(.letter("q"))
        tap(.letter("w"))
        #expect(session.composition == "Qw")
        #expect(input.shift == .off)
    }

    @Test func aDoubleTapOnShiftIsCapsLock() {
        var now: TimeInterval = 100
        let input = KeyboardInput(session: session, apply: { _ in }, nextKeyboard: {}, now: { now })
        input.update(frames: Self.frames, bounds: CGRect(x: 0, y: 0, width: 300, height: 150))
        for _ in 0..<2 {
            input.touchBegan(1, at: centre(.shift))
            input.touchEnded(1, at: centre(.shift))
            now += 0.1
        }
        #expect(input.shift == .capsLock)
        input.touchBegan(1, at: centre(.letter("q")))
        input.touchEnded(1, at: centre(.letter("q")))
        input.touchBegan(1, at: centre(.letter("w")))
        input.touchEnded(1, at: centre(.letter("w")))
        #expect(session.composition == "QW")
    }

    @Test func theKeyboardStartsShiftedWhenTheFieldAsksAndOnAnEmptyComposition() {
        tap(.letter("q"))
        input.reset(for: .sentences)
        #expect(input.shift == .shifted)
        #expect(session.composition.isEmpty)
        tap(.letter("q"))
        #expect(session.composition == "Q")
    }

    // MARK: Other keys

    @Test func spaceReturnAndSymbolsGoThroughTheSession() {
        tap(.space)
        #expect(log.edits == [.insert(" ")])
        tap(.letter("q"))
        tap(.symbol("7"))
        #expect(session.composition == "q7")
        tap(.return)
        #expect(log.edits.last == .insert("q7"))
    }

    @Test func thePageKeySwitchesWhenLiftedAndGlobeCallsBack() {
        input.touchBegan(1, at: centre(.page(.numbers)))
        #expect(input.page == .letters)
        input.touchEnded(1, at: centre(.page(.numbers)))
        #expect(input.page == .numbers)
        tap(.nextKeyboard)
        #expect(log.nextKeyboard == 1)
    }

    // MARK: Delete

    @Test func deleteActsOnLandingAndRepeatsWhileHeldFasterAndFaster() async throws {
        tap(.letter("q")); tap(.letter("w")); tap(.letter("e")); tap(.letter("r"))
        input.touchBegan(1, at: centre(.delete))
        #expect(session.composition == "qwe")
        // Nothing more before the initial delay.
        try await Task.sleep(for: .milliseconds(200))
        #expect(session.composition == "qwe")
        try await Task.sleep(for: .milliseconds(450))
        #expect(session.composition.count < 3)
        #expect(log.repeats >= 1)
        input.touchEnded(1, at: centre(.delete))
        let after = session.composition
        try await Task.sleep(for: .milliseconds(300))
        #expect(session.composition == after, "lifting stops the repeat")
    }

    @Test func aDeleteThatIsCancelledStopsRepeating() async throws {
        tap(.letter("q")); tap(.letter("w")); tap(.letter("e"))
        input.touchBegan(1, at: centre(.delete))
        input.touchCancelled(1)
        try await Task.sleep(for: .milliseconds(600))
        #expect(session.composition == "qw")
    }

    // MARK: Hold space (FR-047)

    @Test func holdingSpaceFiresOnceAndTheLiftInsertsNoSpace() async throws {
        input.touchBegan(1, at: centre(.space))
        #expect(log.holds == 0)
        try await Task.sleep(for: .milliseconds(120))
        #expect(log.holds == 1)
        input.touchEnded(1, at: centre(.space))
        #expect(log.edits.isEmpty, "a hold is not a space")
        #expect(log.released == [.space])
        #expect(log.holds == 1)
    }

    @Test func aQuickTapOnSpaceIsStillASpace() async throws {
        tap(.space)
        try await Task.sleep(for: .milliseconds(120))
        #expect(log.holds == 0)
        #expect(log.edits == [.insert(" ")])
    }

    @Test func slidingOffSpaceBeforeTheDelayCancelsTheHold() async throws {
        input.touchBegan(1, at: centre(.space))
        input.touchMoved(1, to: centre(.return))
        try await Task.sleep(for: .milliseconds(120))
        #expect(log.holds == 0)
    }

    @Test func otherKeysDoNotStartAHold() async throws {
        input.touchBegan(1, at: centre(.letter("q")))
        try await Task.sleep(for: .milliseconds(120))
        #expect(log.holds == 0)
    }

    @Test func keysTypedWhileSpaceIsStillHeldAreNotBlocked() async throws {
        input.touchBegan(1, at: centre(.space))
        try await Task.sleep(for: .milliseconds(120))
        tap(.letter("q"), touch: 2)
        #expect(session.composition == "q", "after the hold, the held finger no longer holds up other keys")
    }
}
