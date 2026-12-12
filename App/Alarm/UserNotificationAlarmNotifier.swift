import Foundation
import LiteracyKit
import UserNotifications

/// The alarm's local notifications (012-alarm-practice, story 5): a warning when an alarm may not ring, and a backup a
/// minute after each ring time that shows only if the alarm never sounded.
struct UserNotificationAlarmNotifier: AlarmNotifying {
    private var center: UNUserNotificationCenter { .current() }

    private static func id(_ alarmID: UUID) -> String { "alarm-backup-\(alarmID)" }

    func warn(alarm: Alarm, problem: AlarmProblem) async {
        let content = UNMutableNotificationContent()
        content.title = alarm.label.isEmpty ? "An alarm may not ring" : "\(alarm.label) may not ring"
        content.body = switch problem {
        case .permissionOff: "literacy isn't allowed to set alarms. Allow it in Settings."
        case .notRegistered: "The system holds no alarm for it. Open Alarms to set it again."
        }
        try? await center.add(UNNotificationRequest(identifier: "alarm-warn-\(alarm.id)-\(problem.rawValue)", content: content, trigger: nil))
    }

    func scheduleBackup(alarmID: UUID, at date: Date) async {
        await removeBackup(alarmID: alarmID)
        let content = UNMutableNotificationContent()
        content.title = "Your alarm didn't ring"
        content.body = "Open literacy to check your alarms."
        content.sound = .default
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        try? await center.add(UNNotificationRequest(identifier: Self.id(alarmID), content: content,
                                                    trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
    }

    func removeBackup(alarmID: UUID) async {
        let ids = [Self.id(alarmID)]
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
