import Foundation

/// The system's alarm service as the coordinator needs it (AlarmKit in the app, a fake in tests). The app cannot disable the system's
/// Stop button, so a follow-up alarm enforces the challenge. Only meeting the challenge cancels it.
public protocol AlarmScheduling: Sendable {
    /// Asks to set alarms if not asked yet. False if the user refused.
    func requestPermission() async -> Bool
    /// True if alarms are allowed now. Never asks.
    func permissionGranted() async -> Bool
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
    /// Sets the alarm's re-rings at these dates (deterministic ids, one per date). They ring even if the app is gone.
    /// It replaces an earlier chain.
    func scheduleReRings(alarmID: UUID, at dates: [Date]) async throws
    /// Removes the alarm's re-rings that have not rung.
    func cancelReRings(alarmID: UUID) async
    /// Silences the alarm that rings now.
    func stopRinging(alarmID: UUID) async
}

/// Why an alarm may not ring.
public enum AlarmProblem: String, Sendable, Equatable {
    case permissionOff, notRegistered
}

/// Local notifications as the coordinator needs them (UserNotifications in the app, a fake in tests).
public protocol AlarmNotifying: Sendable {
    /// Tells the user the alarm may not ring.
    func warn(alarm: Alarm, problem: AlarmProblem) async
    /// Replaces the alarm's backups with these (one-time, dated). An empty list removes them.
    func setBackups(alarmID: UUID, _ backups: [AlarmBackup]) async
    func removeBackup(alarmID: UUID) async
    /// Asks for notification permission if not asked yet. False if refused.
    func requestPermission() async -> Bool
    func permissionGranted() async -> Bool
}
