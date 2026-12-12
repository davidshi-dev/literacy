import AlarmKit
import LiteracyKit
import SwiftUI

/// The system alarm service (AlarmKit, iOS 26) behind the kit's `AlarmScheduling` (012-alarm-practice, research R1,
/// R2). Alarms sound through silent mode and focus with the app's own 1-minute sound (AlarmRing.wav). The system's Stop cannot be held
/// back, so its intent asks the coordinator to ring again a minute later. "Answer" opens the challenge. The follow-up
/// of each alarm (the re-ring after Stop, or a snooze) is a second system alarm. Its id comes from the alarm's id, so
/// scheduling one replaces the earlier one.
struct SystemAlarmScheduler: AlarmScheduling {
    private var manager: AlarmManager { .shared }

    /// The system id of an alarm's follow-up: the alarm's id with its last byte flipped.
    static func followUpID(_ id: UUID) -> UUID {
        var bytes = id.uuid
        bytes.15 ^= 0xFF
        return UUID(uuid: bytes)
    }

    func permissionGranted() async -> Bool { manager.authorizationState == .authorized }

    func requestPermission() async -> Bool {
        switch manager.authorizationState {
        case .authorized: return true
        case .denied: return false
        case .notDetermined: return (try? await manager.requestAuthorization()) == .authorized
        @unknown default: return false
        }
    }

    private func systemSchedule(_ alarm: LiteracyKit.Alarm, _ next: Date) -> AlarmKit.Alarm.Schedule {
        alarm.repeatDays.isEmpty
            ? .fixed(next)
            : .relative(.init(time: .init(hour: alarm.hour, minute: alarm.minute),
                              repeats: .weekly(alarm.repeatDays.compactMap(Self.weekday).sorted { $0.rawValue < $1.rawValue })))
    }

    /// The label is not readable back from AlarmKit, so the one last scheduled is kept in the app group's defaults.
    private static let labelsKey = "alarmScheduledLabels"

    func holds(_ alarm: LiteracyKit.Alarm, at next: Date) async -> Bool {
        guard let held = (try? manager.alarms)?.first(where: { $0.id == alarm.id }) else { return false }
        if held.state == .alerting { return true } // schedule() leaves a ringing alarm alone too
        let labels = AppGroup.defaults.dictionary(forKey: Self.labelsKey) as? [String: String]
        return held.schedule == systemSchedule(alarm, next) && labels?[alarm.id.uuidString] == alarm.label
    }

    func schedule(_ alarm: LiteracyKit.Alarm, at next: Date) async throws {
        let schedule = systemSchedule(alarm, next)
        // Opening the app while this alarm sounds must not silence it. The follow-up handles its ring.
        if (try? manager.alarms)?.contains(where: { $0.id == alarm.id && $0.state == .alerting }) == true { return }
        try? manager.cancel(id: alarm.id)
        _ = try await manager.schedule(id: alarm.id, configuration: configuration(alarm.id, label: alarm.label, schedule: schedule))
        var labels = AppGroup.defaults.dictionary(forKey: Self.labelsKey) as? [String: String] ?? [:]
        labels[alarm.id.uuidString] = alarm.label
        AppGroup.defaults.set(labels, forKey: Self.labelsKey)
    }

    /// What AlarmKit holds, one line each, for the diagnostics log.
    func dump() -> [String] {
        ((try? manager.alarms) ?? []).map { "held \($0.id.uuidString.prefix(8)) state=\($0.state) schedule=\($0.schedule.map { "\($0)" } ?? "none")" }
    }

    func cancel(alarmID: UUID) async {
        try? manager.cancel(id: alarmID)
        await cancelFollowUp(alarmID: alarmID)
    }

    func scheduleFollowUp(alarmID: UUID, at date: Date) async throws {
        let id = Self.followUpID(alarmID)
        try? manager.cancel(id: id)
        _ = try await manager.schedule(id: id, configuration: configuration(alarmID, label: "", schedule: .fixed(date)))
    }

    func cancelFollowUp(alarmID: UUID) async {
        try? manager.cancel(id: Self.followUpID(alarmID))
    }

    /// The system id of an alarm's `index`th re-ring (1...6): the alarm's id with its last byte flipped by the index.
    /// Flipping again by the same index gives the alarm's id back.
    /// Matches `AlarmCoordinator.reRingCount` (main-actor isolated, so not read here).
    static let reRingCount = 6

    static func reRingID(_ id: UUID, _ index: Int) -> UUID {
        var bytes = id.uuid
        bytes.15 ^= UInt8(index)
        return UUID(uuid: bytes)
    }

    /// Fixed system alarms, so they ring with the app not running. Setting the chain replaces the earlier one.
    func scheduleReRings(alarmID: UUID, at dates: [Date]) async throws {
        await cancelReRings(alarmID: alarmID)
        for (offset, date) in dates.enumerated() {
            _ = try await manager.schedule(id: Self.reRingID(alarmID, offset + 1),
                                           configuration: configuration(alarmID, label: "", schedule: .fixed(date)))
        }
    }

    func cancelReRings(alarmID: UUID) async {
        for index in 1...Self.reRingCount { try? manager.cancel(id: Self.reRingID(alarmID, index)) }
    }

    /// Stops the alarm and its follow-up only while they alert. `stop` on a one-shot alarm deletes it, and the
    /// coordinator has just scheduled the follow-up that brings the alarm back.
    func stopRinging(alarmID: UUID) async {
        let alerting = Set(((try? manager.alarms) ?? []).filter { $0.state == .alerting }.map(\.id))
        for id in [alarmID, Self.followUpID(alarmID)] where alerting.contains(id) { try? manager.stop(id: id) }
    }

    /// The system alarms that started to ring, as the ids of the alarms they can belong to (itself, or the alarm it
    /// follows up). The caller keeps the ones that are alarms. A system alarm that already rings is not reported
    /// again, so scheduling a follow-up (which changes the list) does not loop.
    var started: AsyncStream<[UUID]> {
        AsyncStream { continuation in
            let task = Task {
                var ringing: Set<UUID> = []
                for await alarms in manager.alarmUpdates {
                    let now = Set(alarms.filter { $0.state == .alerting }.map(\.id))
                    let new = now.subtracting(ringing)
                    ringing = now
                    if !new.isEmpty { continuation.yield(new.flatMap { id in [id, Self.followUpID(id)] + (1...Self.reRingCount).map { Self.reRingID(id, $0) } }) }
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func configuration(_ alarmID: UUID, label: String, schedule: AlarmKit.Alarm.Schedule)
        -> AlarmManager.AlarmConfiguration<AlarmData> {
        let answer = AlarmButton(text: "Answer", textColor: .white, systemImageName: "rectangle.on.rectangle.angled")
        let presentation = AlarmPresentation(alert: .init(title: LocalizedStringResource(stringLiteral: label.isEmpty ? "Alarm" : label),
                                                          secondaryButton: answer, secondaryButtonBehavior: .custom))
        return .alarm(schedule: schedule,
                      attributes: AlarmAttributes(presentation: presentation, metadata: AlarmData(label: label), tintColor: .orange),
                      stopIntent: StopAlarmIntent(alarmID: alarmID.uuidString),
                      secondaryIntent: AnswerAlarmIntent(alarmID: alarmID.uuidString),
                      sound: .named("AlarmRing.wav"))
    }

    /// `Calendar` weekday number (1 Sunday ... 7 Saturday) as AlarmKit's.
    private static func weekday(_ number: Int) -> Locale.Weekday? {
        [1: .sunday, 2: .monday, 3: .tuesday, 4: .wednesday, 5: .thursday, 6: .friday, 7: .saturday][number]
    }
}
