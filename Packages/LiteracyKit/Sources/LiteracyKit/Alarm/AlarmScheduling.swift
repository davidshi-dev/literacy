import Foundation

/// The system's alarm service as the coordinator needs it (AlarmKit in the app, a fake in tests). The system's
/// Stop button can't be held back, so the challenge is enforced by a follow-up alarm that only meeting it cancels.
public protocol AlarmScheduling: Sendable {
    /// Asks to set alarms if not asked yet; false when the user refused.
    func requestPermission() async -> Bool
    /// Schedules the alarm at its next ring time (and its repeats), replacing an earlier schedule.
    func schedule(_ alarm: Alarm, at next: Date) async throws
    /// Removes the alarm's own schedule (it was turned off or deleted).
    func cancel(alarmID: UUID) async
    /// Schedules the alarm to ring again at `date`, replacing an earlier follow-up. Used for the one-minute
    /// re-ring after Stop and for snooze.
    func scheduleFollowUp(alarmID: UUID, at date: Date) async throws
    /// Removes the follow-up.
    func cancelFollowUp(alarmID: UUID) async
    /// Silences the alarm ringing now.
    func stopRinging(alarmID: UUID) async
}
