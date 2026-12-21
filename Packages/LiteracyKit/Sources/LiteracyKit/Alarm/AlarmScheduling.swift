import Foundation

/// The system's alarm service as the coordinator needs it (AlarmKit in the app, a fake in tests). The app cannot disable the system's
/// Stop button, so held rings enforce the challenge. Only meeting the challenge releases them.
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
    /// Holds the alarm's extra rings at exactly these dates (one system alarm each, deterministic ids), replacing the earlier
    /// ones. They ring even if the app is gone: the next ring after Stop or a snooze, and the backups after it.
    func hold(alarmID: UUID, at dates: [Date]) async throws
    /// Removes the alarm's extra rings that have not rung.
    func release(alarmID: UUID) async
    /// Cancels every system alarm that is neither one of these alarms nor a held ring, so the system holds only what the app
    /// knows. One that is alerting is left until it stops. Returns how many it cancelled.
    func sweep(keeping alarmIDs: Set<UUID>) async -> Int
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
