import Foundation
import Testing
@testable import LiteracyKit

struct DailyNudgeTests {
    var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    @Test func offSchedulesNothing() async {
        let plan = await DailyNudge.plan(minutesOfDay: nil, now: at(5, 9), calendar: calendar) { _ in false }
        #expect(plan.isEmpty)
    }

    @Test func schedulesTheTimeOnEachDayWithDueWordsOnly() async {
        let due: Set<Int> = [5, 7]   // days of the month with due words
        let plan = await DailyNudge.plan(minutesOfDay: 20 * 60 + 30, now: at(5, 9), calendar: calendar) { due.contains(calendar.component(.day, from: $0)) }
        #expect(plan == [at(5, 20, 30), at(7, 20, 30)])
    }

    @Test func todayIsSkippedOncePastTheTimeAndTheDueCheckIsAskedAtTheFireTime() async {
        let plan = await DailyNudge.plan(minutesOfDay: 8 * 60, now: at(5, 9), calendar: calendar) { $0.timeIntervalSince1970.truncatingRemainder(dividingBy: 86400) == 8 * 3600 }
        #expect(plan.first == at(6, 8))
        #expect(plan.count == DailyNudge.daysAhead - 1)
    }

    @Test func theTimeIsStoredClampedAndClearable() {
        let preferences = PracticePreferences(defaults: UserDefaults(suiteName: "nudge.\(UUID().uuidString)")!)
        #expect(preferences.nudgeMinutes == nil)
        preferences.nudgeMinutes = 20 * 60
        #expect(preferences.nudgeMinutes == 1200)
        preferences.nudgeMinutes = nil
        #expect(preferences.nudgeMinutes == nil)
    }

    actor Recorder: NudgeScheduling {
        var last: [Date]?
        func requestPermission() async -> Bool { true }
        func replace(with fireDates: [Date]) { last = fireDates }
    }
    actor Due {
        var days: Set<Int> = [5]
        func clear() { days = [] }
        func has(_ date: Date, _ calendar: Calendar) -> Bool { days.contains(calendar.component(.day, from: date)) }
    }

    @Test func aDayEmptiedByPracticeNoLongerFiresOnTheNextRefresh() async {
        let recorder = Recorder(), due = Due(), calendar = calendar
        await DailyNudge.refresh(recorder, minutesOfDay: 20 * 60, now: at(5, 9), calendar: calendar) { await due.has($0, calendar) }
        #expect(await recorder.last == [at(5, 20)])
        await due.clear()   // the owner practised every due word
        await DailyNudge.refresh(recorder, minutesOfDay: 20 * 60, now: at(5, 12), calendar: calendar) { await due.has($0, calendar) }
        #expect(await recorder.last == [])
    }
}
