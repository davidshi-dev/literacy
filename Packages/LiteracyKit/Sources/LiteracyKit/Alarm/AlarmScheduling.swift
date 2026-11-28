import Foundation

/// The system's alarm service as the coordinator needs it (AlarmKit in the app, a fake in tests). The app cannot disable the system's
/// Stop button, so a follow-up alarm enforces the challenge. Only meeting the challenge cancels it.
public protocol AlarmScheduling: Sendable {
    /// Asks to set alarms if not asked yet. False if the user refused.
    func requestPermission() async -> Bool
    /// Schedules the alarm at its next ring time (and its repeats). It replaces an earlier schedule.
    func schedule(_ alarm: Alarm, at next: Date) async throws
    /// True if the system already holds exactly this schedule for the alarm (its time, days and label). Then it is left alone:
    /// a schedule replaces by cancelling first, and a refusal after that would lose a healthy alarm.
    func holds(_ alarm: Alarm, at next: Date) async -> Bool
    /// Removes the alarm's own schedule (the user turned it off or deleted it).
    func cancel(alarmID: UUID) async
    /// Schedules the alarm to ring again at `date`. It replaces an earlier follow-up. It is for the one-minute
    /// re-ring after Stop and for snooze.
    func scheduleFollowUp(alarmID: UUID, at date: Date) async throws
    /// Removes the follow-up.
    func cancelFollowUp(alarmID: UUID) async
    /// Silences the alarm that rings now.
    func stopRinging(alarmID: UUID) async
}
