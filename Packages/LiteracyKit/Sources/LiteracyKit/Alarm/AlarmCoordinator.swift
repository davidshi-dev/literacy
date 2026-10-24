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

    /// The alarms rang. Alarms already ringing (a follow-up) keep their challenge; new ones join it.
    public func ring(_ alarmIDs: [UUID]) async {
        for id in alarmIDs {
            try? await scheduler.scheduleFollowUp(alarmID: id, at: clock.now.addingTimeInterval(Self.followUpDelay))
        }
        let fresh = alarmIDs.filter { rings[$0] == nil }
        settings.markPending(alarmIDs)
        for id in fresh {
            let ring = AlarmHistory.Ring(alarmID: id, rangAt: clock.now)
            rings[id] = ring
            history.save(ring)
        }
        guard challenge == nil else { return }
        let challenge = makeChallenge()
        challenge.onAnswer = { [weak self] correct in await self?.answered(correct: correct) }
        self.challenge = challenge
    }

    /// The system Stop was pressed (its intent): the alarm comes back a minute later unless the challenge is met.
    public func stopped(alarmID: UUID) async {
        try? await scheduler.scheduleFollowUp(alarmID: alarmID, at: clock.now.addingTimeInterval(Self.followUpDelay))
    }

    /// Snooze: every ringing alarm is silenced for 9 minutes and the challenge gains a card.
    public func snooze() async {
        guard let challenge else { return }
        challenge.snooze()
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
