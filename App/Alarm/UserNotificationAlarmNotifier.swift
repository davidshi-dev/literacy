import Foundation
import LiteracyKit
import UserNotifications

/// The alarm's local notifications (012-alarm-practice, story 5): a warning when an alarm may not ring, and a backup a
/// minute after each ring time that shows only if the alarm never sounded.
struct UserNotificationAlarmNotifier: AlarmNotifying {
    private var center: UNUserNotificationCenter { .current() }

    /// One request per weekday for a repeating alarm (a calendar trigger can't name several days); 0 for a one-time alarm.
    static let backupPrefix = "alarm-backup-"
    static let warnPrefix = "alarm-warn-"
    private static func ids(_ alarmID: UUID) -> [String] { (0...7).map { "\(backupPrefix)\(alarmID)-\($0)" } }

    func warn(alarm: Alarm, problem: AlarmProblem) async {
        let content = UNMutableNotificationContent()
        content.title = alarm.label.isEmpty ? "An alarm may not ring" : "\(alarm.label) may not ring"
        content.body = switch problem {
        case .permissionOff: "literacy isn't allowed to set alarms. Allow it in Settings."
        case .notRegistered: "The system holds no alarm for it. Open Alarms to set it again."
        }
        try? await center.add(UNNotificationRequest(identifier: "\(Self.warnPrefix)\(alarm.id)-\(problem.rawValue)", content: content, trigger: nil))
    }

    func scheduleBackup(alarmID: UUID, at date: Date, repeatDays: Set<Int>) async {
        await removeBackup(alarmID: alarmID)
        let content = UNMutableNotificationContent()
        content.title = "Your alarm didn't ring"
        content.body = "Open literacy to check your alarms."
        content.sound = .default
        let time = Calendar.current.dateComponents([.hour, .minute], from: date)
        let requests: [(Int, DateComponents, Bool)] = repeatDays.isEmpty
            ? [(0, Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date), false)]
            : repeatDays.sorted().map { day in
                var parts = time
                parts.weekday = day
                return (day, parts, true)
            }
        for (n, parts, repeats) in requests {
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: repeats)
            try? await center.add(UNNotificationRequest(identifier: Self.ids(alarmID)[n], content: content, trigger: trigger))
        }
    }

    func removeBackup(alarmID: UUID) async {
        let ids = Self.ids(alarmID)
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    func requestPermission() async -> Bool {
        if (try? await center.requestAuthorization(options: [.alert, .sound])) == true { return true }
        return await permissionGranted()
    }

    func permissionGranted() async -> Bool {
        let status = await center.notificationSettings().authorizationStatus
        return status == .authorized || status == .provisional || status == .ephemeral
    }
}
