import Testing
@testable import KeyboardCommon
@testable import LiteracyKit

/// 004-keyboard-translate-and-capture FR-034.
struct ShiftStateTests {
    @Test func startsOff() {
        #expect(ShiftState().mode == .off)
    }

    @Test func oneTapShiftsTheNextLetterOnly() {
        var shift = ShiftState()
        shift.tap(at: 0)
        #expect(shift.mode == .shifted)
        shift.typedLetter()
        #expect(shift.mode == .off)
    }

    @Test func aSlowSecondTapTurnsShiftOff() {
        var shift = ShiftState()
        shift.tap(at: 0)
        shift.tap(at: ShiftState.doubleTapWindow + 0.5)
        #expect(shift.mode == .off)
    }

    @Test func aDoubleTapTurnsCapsLockOnAndLettersKeepIt() {
        var shift = ShiftState()
        shift.tap(at: 10)
        shift.tap(at: 10 + ShiftState.doubleTapWindow / 2)
        #expect(shift.mode == .capsLock)
        shift.typedLetter()
        shift.typedLetter()
        #expect(shift.mode == .capsLock)
    }

    @Test func aTapTurnsCapsLockOff() {
        var shift = ShiftState()
        shift.tap(at: 0)
        shift.tap(at: 0.1)
        shift.tap(at: 5)
        #expect(shift.mode == .off)
    }

    @Test func aLetterBetweenTwoTapsIsNotADoubleTap() {
        var shift = ShiftState()
        shift.tap(at: 0)
        shift.typedLetter()
        shift.tap(at: 0.1)
        #expect(shift.mode == .shifted)
    }

    @Test func theFieldsCapitalizationSetsTheStartingState() {
        var shift = ShiftState()
        shift.start(for: .sentences)
        #expect(shift.mode == .shifted)
        shift.start(for: .words)
        #expect(shift.mode == .shifted)
        shift.start(for: .allCharacters)
        #expect(shift.mode == .capsLock)
        shift.start(for: .none)
        #expect(shift.mode == .off)
    }

    @Test func aTapRightAfterTheStartIsNotADoubleTap() {
        var shift = ShiftState()
        shift.tap(at: 0)
        shift.start(for: .sentences)
        shift.tap(at: 0.1)
        #expect(shift.mode == .off)
    }
}

/// 004-keyboard-translate-and-capture FR-035.
struct DeleteRepeatTests {
    @Test func repeatingStartsAfterAShortHold() {
        #expect(DeleteRepeat.delay(beforeRepeat: 0) == .milliseconds(400))
    }

    @Test func theRepeatsGetFasterTheLongerItIsHeldDownToALimit() {
        let delays = (1..<60).map { DeleteRepeat.delay(beforeRepeat: $0) }
        #expect(delays[0] < DeleteRepeat.delay(beforeRepeat: 0))
        for (earlier, later) in zip(delays, delays.dropFirst()) { #expect(later <= earlier) }
        #expect(delays.last! < delays.first!)
        #expect(delays.last! == DeleteRepeat.fastest)
        #expect(delays.allSatisfy { $0 >= DeleteRepeat.fastest })
    }
}
