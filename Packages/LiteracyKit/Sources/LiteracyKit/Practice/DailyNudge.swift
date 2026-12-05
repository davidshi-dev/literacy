import Foundation

/// The system's notification service as the daily nudge needs it (UserNotifications in the app, a fake in tests).
public protocol NudgeScheduling: Sendable {
    /// Asks to send notifications if not asked yet. False if the user refused.
    func requestPermission() async -> Bool
    /// Makes these the only pending nudges; an empty list clears them.
    func replace(with fireDates: [Date]) async
}

/// 013 Story 1: the daily nudge fires at the user's time, only on days with due words. A notification cannot check at fire time,
/// so the next days are scheduled ahead, each only if words are due by then; every app opening plans them again.
public enum DailyNudge {
    public static let daysAhead = 7

    /// The fire times in the next `daysAhead` days (today if its time is still ahead) on which `hasDue` says words are due.
    public static func plan(minutesOfDay: Int?, now: Date, calendar: Calendar = .current,
                            hasDue: @Sendable (Date) async -> Bool) async -> [Date] {
        guard let minutesOfDay else { return [] }
        var fires: [Date] = []
        for offset in 0..<daysAhead {
            guard let day = calendar.date(byAdding: .day, value: offset, to: now),
                  let fire = calendar.date(bySettingHour: minutesOfDay / 60, minute: minutesOfDay % 60, second: 0, of: day),
                  fire > now, await hasDue(fire) else { continue }
            fires.append(fire)
        }
        return fires
    }
}

extension DailyNudge {
    /// Plans again and makes the plan the scheduled one. Run when the app opens, when the time changes and when the app leaves
    /// the foreground, so a day that practice has emptied no longer fires.
    public static func refresh(_ scheduler: any NudgeScheduling, minutesOfDay: Int?, now: Date, calendar: Calendar = .current,
                               hasDue: @Sendable (Date) async -> Bool) async {
        await scheduler.replace(with: await plan(minutesOfDay: minutesOfDay, now: now, calendar: calendar, hasDue: hasDue))
    }
}
