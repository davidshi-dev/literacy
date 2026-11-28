import Foundation
import Testing
@testable import LiteracyKit

struct AlarmSettingsTests {
    let suite = ScratchDefaults.suite("AlarmSettingsTests")
    var settings: AlarmSettings { AlarmSettings(defaults: UserDefaults(suiteName: suite)!) }
    let clock = FakeWallClock(Date(timeIntervalSince1970: 1_700_000_000)) // Tue 2023-11-14 22:13:20 UTC


    @Test func alarmsAreSavedAndComeBack() throws {
        let alarm = Alarm(hour: 7, minute: 30, repeatDays: [2, 3], label: "Work")
        settings.add(alarm)
        #expect(settings.alarms == [alarm])
        var changed = alarm
        changed.label = "Gym"
        try settings.update(changed)
        try settings.setOn(alarm.id, false)
        #expect(settings.alarms.first?.label == "Gym" && settings.alarms.first?.isOn == false)
        try settings.delete(alarm.id)
        #expect(settings.alarms.isEmpty)
    }

    @Test func aOneTimeAlarmRingsAtTheNextTimeItComesRound() {
        #expect(Alarm(hour: 23, minute: 0).nextRing(clock: clock) == clock.now.addingTimeInterval(46 * 60 + 40))
        #expect(Alarm(hour: 6, minute: 0).nextRing(clock: clock) == clock.now.addingTimeInterval(7 * 3600 + 46 * 60 + 40))
    }

    @Test func aWeeklyAlarmRingsOnTheNearestOfItsDays() {
        // Today is Tuesday (3); 21:00 has passed, so Wednesday (4) comes before the next Tuesday.
        let alarm = Alarm(hour: 21, minute: 0, repeatDays: [3, 4])
        #expect(alarm.nextRing(clock: clock) == clock.now.addingTimeInterval(22 * 3600 + 46 * 60 + 40))
        #expect(Alarm(hour: 21, minute: 0, repeatDays: [3]).nextRing(clock: clock)
                == clock.now.addingTimeInterval(6 * 86_400 + 22 * 3600 + 46 * 60 + 40))
    }

    @Test func aWeekendAlarmRingsOnTheNearestOfSaturdayAndSunday() {
        // Today is Tuesday: Saturday (7) comes before Sunday (1).
        let alarm = Alarm(hour: 21, minute: 0, repeatDays: [1, 7])
        #expect(alarm.nextRing(clock: clock) == clock.now.addingTimeInterval(3 * 86_400 + 22 * 3600 + 46 * 60 + 40))
        #expect(Alarm(hour: 21, minute: 0, repeatDays: [1]).nextRing(clock: clock)!
                == clock.now.addingTimeInterval(4 * 86_400 + 22 * 3600 + 46 * 60 + 40))
    }

    @Test func anAlarmThatIsOffHasNoNextRing() {
        #expect(Alarm(hour: 23, minute: 0, isOn: false).nextRing(clock: clock) == nil)
    }

    @Test func anAlarmWithAPendingChallengeCannotBeTurnedOffEditedOrDeletedAndSaysWhy() throws {
        let alarm = Alarm(hour: 7, minute: 0)
        settings.add(alarm)
        settings.markPending([alarm.id])
        #expect(settings.lockReason(for: alarm.id) != nil)
        #expect(throws: AlarmLocked.self) { try settings.setOn(alarm.id, false) }
        #expect(throws: AlarmLocked.self) { try settings.update(alarm) }
        #expect(throws: AlarmLocked.self) { try settings.delete(alarm.id) }
        #expect(settings.alarms == [alarm])
        settings.clearPending([alarm.id])
        #expect(settings.lockReason(for: alarm.id) == nil)
        try settings.setOn(alarm.id, false)
    }

    @Test func theLockSurvivesARestart() {
        let alarm = Alarm(hour: 7, minute: 0)
        let before = settings
        before.add(alarm)
        before.markPending([alarm.id])
        let afterRestart = settings // a fresh AlarmSettings on the same suite
        #expect(afterRestart.alarms == [alarm])
        #expect(afterRestart.lockReason(for: alarm.id) != nil)
    }

    @Test func aOneTimeAlarmTurnsOffWhenItsChallengeIsMetAndAWeeklyOneStaysOn() {
        let once = Alarm(hour: 7, minute: 0), weekly = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(once)
        settings.add(weekly)
        settings.markPending([once.id, weekly.id])
        settings.finishRing([once.id, weekly.id])
        #expect(settings.alarms.map(\.isOn) == [false, true])
        #expect(settings.lockReason(for: once.id) == nil && settings.lockReason(for: weekly.id) == nil)
    }
}
