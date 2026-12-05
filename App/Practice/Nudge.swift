import LiteracyKit
import SwiftUI
import UserNotifications

/// Schedules the daily talk reminder as local notifications that open Talk when tapped.
struct SystemNudgeScheduler: NudgeScheduling {
    private static let prefix = "daily-talk-"

    func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func replace(with fireDates: [Date]) async {
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.prefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        let content = UNMutableNotificationContent()
        content.title = "Time to talk"
        content.body = "Your words are due. Have a short conversation with them."
        content.sound = .default
        for date in fireDates {
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            let request = UNNotificationRequest(identifier: Self.prefix + "\(Int(date.timeIntervalSince1970))", content: content,
                                                trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
            try? await center.add(request)
        }
    }
}

extension AppServices {
    static var resolvedNudgeScheduler: any NudgeScheduling {
        #if DEBUG
        UITestProfile.nudgeScheduler ?? SystemNudgeScheduler()
        #else
        SystemNudgeScheduler()
        #endif
    }

    /// Plans the reminders again: on opening the app and when the user changes the time.
    func refreshNudge() async {
        let id = languages.language.id, native = languages.native.minimalIdentifier, store = store
        let dates = await DailyNudge.plan(minutesOfDay: practicePreferences.nudgeMinutes, now: Date()) { fire in
            ((try? await store.dueWords(language: id, native: native, limit: 1, now: fire)) ?? []).isEmpty == false
        }
        await nudgeScheduler.replace(with: dates)
    }
}

/// The reminder's switch and time in practice's settings; off until set.
struct NudgeSection: View {
    let services: AppServices
    @State private var minutes: Int?
    @State private var refused = false

    init(services: AppServices) {
        self.services = services
        _minutes = State(initialValue: services.practicePreferences.nudgeMinutes)
    }

    private var time: Binding<Date> {
        Binding(get: {
            Calendar.current.date(bySettingHour: (minutes ?? 1200) / 60, minute: (minutes ?? 1200) % 60, second: 0, of: Date()) ?? Date()
        }, set: { set(Calendar.current.component(.hour, from: $0) * 60 + Calendar.current.component(.minute, from: $0)) })
    }

    private func set(_ value: Int?) {
        minutes = value
        services.practicePreferences.nudgeMinutes = value
        Task { await services.refreshNudge() }
    }

    var body: some View {
        Section {
            Toggle("Daily talk reminder", isOn: Binding(get: { minutes != nil }, set: { on in
                guard on else { refused = false; return set(nil) }
                Task {
                    if await services.nudgeScheduler.requestPermission() { refused = false; set(1200) } else { refused = true }
                }
            }))
            .accessibilityIdentifier("nudge-toggle")
            if minutes != nil {
                DatePicker("Reminder time", selection: time, displayedComponents: .hourAndMinute)
                    .accessibilityIdentifier("nudge-time")
            }
            SectionNote(refused ? "Notifications are off for this app. Turn them on in Settings to get the reminder."
                                : "A reminder at this time, only on days when words are due. It opens a conversation with them.")
        } header: {
            Text("Talk")
        }
    }
}
