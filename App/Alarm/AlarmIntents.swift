import AppIntents

/// Run by the system when the alarm's Stop is pressed (or its alert tapped), in the app's process. Starts a snooze
/// and opens the app on the cards (012-alarm-practice, research R2).
struct StopAlarmIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop alarm"
    static let openAppWhenRun = true
    static let isDiscoverable = false

    @Parameter(title: "Alarm") var alarmID: String

    init() {}
    init(alarmID: String) { self.alarmID = alarmID }

    @MainActor func perform() async throws -> some IntentResult {
        await AlarmServices.shared.stopped(UUID(uuidString: alarmID))
        return .result()
    }
}

/// The alert's "Answer" button: opens literacy on the alarm's challenge.
struct AnswerAlarmIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Answer alarm"
    static let openAppWhenRun = true
    static let isDiscoverable = false

    @Parameter(title: "Alarm") var alarmID: String

    init() {}
    init(alarmID: String) { self.alarmID = alarmID }

    @MainActor func perform() async throws -> some IntentResult {
        AlarmServices.shared.answer(UUID(uuidString: alarmID))
        return .result()
    }
}
