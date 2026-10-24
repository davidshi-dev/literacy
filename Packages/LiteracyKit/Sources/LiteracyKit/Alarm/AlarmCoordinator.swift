import Foundation
import Observation

/// Runs a ring from first sound to the challenge being met (012-alarm-practice, research R2). The follow-up alarm
/// is scheduled before anything else on a ring and cancelled last on success, so a crash in between can't leave
/// the phone with no alarm. One challenge stops every alarm ringing at once.
@MainActor
@Observable
public final class AlarmCoordinator {
    /// Seconds before the system alarm rings again after Stop.
    public static let followUpDelay: TimeInterval = 60
    /// Seconds a snooze silences the alarm.
    public static let snoozeDelay: TimeInterval = 9 * 60

    /// The challenge of the ring in progress; nil while nothing rings.
    public private(set) var challenge: AlarmChallenge?
    /// The user refused alarms: nothing is scheduled and the list says so.
    public private(set) var permissionRefused = false

    private let settings: AlarmSettings
    private let history: AlarmHistory
    private let scheduler: any AlarmScheduling
    private let clock: any WallClock
    private let makeChallenge: @MainActor () -> AlarmChallenge
    private var rings: [UUID: AlarmHistory.Ring] = [:]

    public init(settings: AlarmSettings, history: AlarmHistory, scheduler: any AlarmScheduling,
                clock: any WallClock = SystemWallClock(), makeChallenge: @escaping @MainActor () -> AlarmChallenge) {
        self.settings = settings
        self.history = history
        self.scheduler = scheduler
        self.clock = clock
        self.makeChallenge = makeChallenge
    }

    /// Schedules every alarm that is on and cancels the others; schedules nothing when permission is refused.
    public func scheduleAll() async {
        guard await scheduler.requestPermission() else {
            permissionRefused = true
            return
        }
        permissionRefused = false
        for alarm in settings.alarms {
            if let next = alarm.nextRing(clock: clock) {
                try? await scheduler.schedule(alarm, at: next)
            } else {
                await scheduler.cancel(alarmID: alarm.id)
            }
        }
    }

    /// Deletes the alarm and its system schedule; throws `AlarmLocked` while its challenge is pending.
    public func delete(_ id: UUID) async throws {
        try settings.delete(id)
        await scheduler.cancel(alarmID: id)
    }

    /// The alarms rang. Alarms already ringing or still pending (a follow-up, also after the app was killed) keep
    /// their challenge and history record; new ones join.
    public func ring(_ alarmIDs: [UUID]) async {
        for id in alarmIDs {
            try? await scheduler.scheduleFollowUp(alarmID: id, at: clock.now.addingTimeInterval(Self.followUpDelay))
        }
        open(alarmIDs)
        guard challenge == nil else { return }
        let challenge = makeChallenge()
        if let needed = settings.cardsNeeded { challenge.resume(needed: needed) }
        settings.cardsNeeded = challenge.needed
        challenge.onAnswer = { [weak self] correct in await self?.answered(correct: correct) }
        self.challenge = challenge
    }

    /// The system Stop was pressed (its intent): the alarm comes back a minute later unless the challenge is met.
    /// The app may never have heard this ring (it was killed), so the alarm is locked and its record opened here.
    /// An alarm that is off or gone has no challenge to hold it to, and neither has one whose latest ring was
    /// already met (a late Stop after the cards were answered).
    public func stopped(alarmID: UUID) async {
        guard let alarm = settings.alarms.first(where: { $0.id == alarmID }), alarm.isOn else { return }
        if let rang = alarm.latestRing(clock: clock),
           history.rings.contains(where: { $0.alarmID == alarmID && ($0.stoppedAt ?? .distantPast) >= rang }) { return }
        try? await scheduler.scheduleFollowUp(alarmID: alarmID, at: clock.now.addingTimeInterval(Self.followUpDelay))
        open([alarmID])
    }

    /// Locks the alarms and keeps one history record per ringing episode: the one still open for a pending
    /// alarm, else a new one. Every alarm still pending (left by a killed app) joins the ringing ones: one
    /// challenge, one saved count, and meeting it ends them all.
    private func open(_ ids: [UUID]) {
        let pending = settings.pendingAlarmIDs
        let ids = ids + pending.subtracting(ids).sorted { $0.uuidString < $1.uuidString }
        for id in ids where rings[id] == nil {
            let resumed = pending.contains(id) ? history.rings.last { $0.alarmID == id && $0.stoppedAt == nil } : nil
            let ring = resumed ?? AlarmHistory.Ring(alarmID: id, rangAt: clock.now)
            rings[id] = ring
            if resumed == nil { history.save(ring) }
        }
        settings.markPending(ids)
    }

    /// Snooze: every ringing alarm is silenced for 9 minutes and the challenge gains a card.
    public func snooze() async {
        guard let challenge else { return }
        challenge.snooze()
        settings.cardsNeeded = challenge.needed
        for id in rings.keys {
            await scheduler.stopRinging(alarmID: id)
            try? await scheduler.scheduleFollowUp(alarmID: id, at: clock.now.addingTimeInterval(Self.snoozeDelay))
            rings[id]?.snoozes += 1
            save(id)
        }
    }

    private func answered(correct: Bool) async {
        for id in rings.keys {
            rings[id]?.cardsAnswered += 1
            if correct { rings[id]?.cardsRight += 1 }
            save(id)
        }
        if let challenge { settings.cardsNeeded = challenge.needed }
        if challenge?.isMet == true { await met() }
    }

    private func save(_ id: UUID) {
        if let ring = rings[id] { history.save(ring) }
    }

    /// The challenge is met: every ringing alarm stops and unlocks, and the follow-ups are cancelled last.
    private func met() async {
        let ids = Array(rings.keys)
        for id in ids {
            rings[id]?.stoppedAt = clock.now
            save(id)
            await scheduler.stopRinging(alarmID: id)
        }
        settings.finishRing(ids)
        for id in ids {
            if settings.alarms.first(where: { $0.id == id })?.isOn == false { await scheduler.cancel(alarmID: id) }
        }
        for id in ids { await scheduler.cancelFollowUp(alarmID: id) }
        rings = [:]
        challenge = nil
    }
}
