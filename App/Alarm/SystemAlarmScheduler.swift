import AlarmKit
import LiteracyKit
import SwiftUI

/// The system alarm service (AlarmKit, iOS 26) behind the kit's `AlarmScheduling` (012-alarm-practice, research R1,
/// R2). Alarms sound through silent mode and focus with the app's own 1-minute sound (AlarmRing.wav). The system's Stop cannot be held
/// back, so its intent asks the coordinator to ring again later (without opening the app). "Answer" opens the challenge.
/// Each held ring of an alarm is its own system alarm.
struct SystemAlarmScheduler: AlarmScheduling {
    private var manager: AlarmManager { .shared }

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
        await stopRinging(alarmID: alarmID)
        await release(alarmID: alarmID)
    }

    /// The system ids of each alarm's held rings, in the app group's defaults. Every ring is its own system alarm with
    /// a fresh id, so replacing the chain never touches the ring that sounds now.
    private static let ringsKey = "alarmHeldRingIDs"
    private static func heldRings() -> [String: [String]] { AppGroup.defaults.dictionary(forKey: ringsKey) as? [String: [String]] ?? [:] }

    private func alertingIDs() -> Set<UUID> { Set(((try? manager.alarms) ?? []).filter { $0.state == .alerting }.map(\.id)) }

    /// Fixed system alarms, so they ring with the app not running. Setting the chain replaces the rings that are not
    /// sounding; one that sounds stays until it is stopped.
    func hold(alarmID: UUID, at dates: [Date]) async throws {
        await release(alarmID: alarmID)
        for date in dates {
            let id = UUID()
            // Recorded first: a sweep between the two steps must not see the ring as an orphan.
            Self.update { $0[alarmID.uuidString, default: []].append(id.uuidString) }
            do { _ = try await manager.schedule(id: id, configuration: configuration(alarmID, label: "", schedule: .fixed(date))) } catch {
                Self.update { $0[alarmID.uuidString]?.removeAll { $0 == id.uuidString } }
                throw error
            }
        }
    }

    /// Cancels the alarm's held rings that are not sounding.
    func release(alarmID: UUID) async {
        let alerting = alertingIDs()
        var gone: [String] = []
        Self.update { held in
            let all = held[alarmID.uuidString] ?? []
            let keep = all.filter { UUID(uuidString: $0).map(alerting.contains) == true }
            gone = all.filter { !keep.contains($0) }
            held[alarmID.uuidString] = keep.isEmpty ? nil : keep
        }
        for id in gone { UUID(uuidString: id).map { try? manager.cancel(id: $0) } }
    }

    private static let mapLock = NSLock()
    /// The one place the ring map is read and written, so two alarms ringing at once cannot lose an id.
    private static func update(_ change: (inout [String: [String]]) -> Void) {
        mapLock.lock(); defer { mapLock.unlock() }
        var held = heldRings()
        change(&held)
        AppGroup.defaults.set(held, forKey: ringsKey)
    }

    func sweep(keeping alarmIDs: Set<UUID>) async -> Int {
        // The system list first, then the map: a hold() in between is then known, not cancelled as an orphan.
        let system = (try? manager.alarms) ?? []
        let known = Set(Self.heldRings().values.flatMap { $0 }.compactMap(UUID.init(uuidString:))).union(alarmIDs)
        let orphans = system.filter { $0.state != .alerting && !known.contains($0.id) }
        for orphan in orphans { try? manager.cancel(id: orphan.id) }
        return orphans.count
    }

    /// Stops the alarm and its held rings only while they alert. `stop` on a one-shot alarm deletes it, and the
    /// coordinator may have just held the rings that bring the alarm back.
    func stopRinging(alarmID: UUID) async {
        let alerting = alertingIDs()
        let ids = [alarmID] + (Self.heldRings()[alarmID.uuidString] ?? []).compactMap(UUID.init(uuidString:))
        for id in ids where alerting.contains(id) { try? manager.stop(id: id) }
    }

    /// The system alarms that started to ring, as the ids of the alarms they can belong to (itself, or the alarm whose
    /// ring it is). The caller keeps the ones that are alarms. A system alarm that already rings is not reported
    /// again, so holding a ring (which changes the list) does not loop.
    var started: AsyncStream<[UUID]> {
        AsyncStream { continuation in
            let task = Task {
                var ringing: Set<UUID> = []
                for await alarms in manager.alarmUpdates {
                    let now = Set(alarms.filter { $0.state == .alerting }.map(\.id))
                    let new = now.subtracting(ringing)
                    ringing = now
                    if new.isEmpty { continue }
                    let owners = Self.heldRings().flatMap { owner, ids in ids.contains { UUID(uuidString: $0).map(new.contains) == true } ? [UUID(uuidString: owner)].compactMap { $0 } : [] }
                    continuation.yield(Array(new) + owners)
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
