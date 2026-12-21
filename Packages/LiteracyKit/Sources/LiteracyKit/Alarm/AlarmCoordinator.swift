import Foundation
import Observation

/// Runs a ring from the first sound to the challenge being met (research R2). On a ring, it schedules the follow-up alarm
/// first. On success, it cancels the follow-up last. So a crash in between cannot leave
/// the phone with no alarm. One challenge stops all alarms that ring at one time.
@MainActor
@Observable
public final class AlarmCoordinator {
    /// Seconds before the alarm rings again after it rang, the cards closed, or the last answer.
    public static let followUpDelay: TimeInterval = AlarmBackup.followUpDelay
    /// Seconds before a test ring.
    public static let testDelay: TimeInterval = 10
    /// Seconds that a snooze (or the system Stop) silences the alarm.
    public static let snoozeDelay: TimeInterval = 9 * 60

    /// Re-rings set in advance for an unanswered ring: each comes this long after the one before (the 1-minute sound, then the snooze).
    public static let reRingStep: TimeInterval = followUpDelay + snoozeDelay
    nonisolated public static let reRingCount = 6

    /// The challenge of the ring in progress. Nil if nothing rings.
    public private(set) var challenge: AlarmChallenge?
    /// The user refused alarms. Nothing is scheduled and the list says so.
    public private(set) var permissionRefused = false
    /// Alarms that the system refused to schedule, or whose follow-up it refused. The list says they may not ring.
    public private(set) var failedIDs: Set<UUID> = []
    /// Alarms with a test ring set and not yet answered or stopped (`settings.testRings`, kept here so the list can observe it).
    public private(set) var testRingPending: Set<UUID> = []

    private let settings: AlarmSettings
    private let history: AlarmHistory
    private let scheduler: any AlarmScheduling
    private let clock: any WallClock
    private let makeChallenge: @MainActor () -> AlarmChallenge
    private let errors: ErrorReporter
    private let notifier: (any AlarmNotifying)?
    private let log: @Sendable (String) -> Void
    private var attending: Task<Void, Never>?
    private var followUpTail: [UUID: Task<Void, Never>] = [:]
    /// The first date of each alarm's held rings, for the log.
    private var heldFirst: [UUID: Date] = [:]
    private var scheduleAllTail: Task<Void, Never>?
    /// Bumped by met() before its first await. A follow-up or snooze started under an earlier value does nothing.
    private var generation = 0
    private var rings: [UUID: AlarmHistory.Ring] = [:]
    /// Snoozed since the last ring or answer. If the user closes the cards, the snooze stays.
    private var snoozed = false
    /// The cards opened (a ring, Answer, Stop or any opening of the app) and no card showed yet.
    private var awaitingFirstCard = false
    /// Re-rings that rang before a new ring record was opened, by alarm: each counts as a snooze (see `open`).
    private var missedReRings: [UUID: Int] = [:]

    /// `errors` records each refused schedule as an error entry with the stage that failed. `log`
    /// receives one line for each step of a ring (ring, follow-up and its time, silence, first card, stop) for the phone's
    /// diagnostics log.
    public init(settings: AlarmSettings, history: AlarmHistory, scheduler: any AlarmScheduling,
                clock: any WallClock = SystemWallClock(), errors: ErrorReporter,
                notifier: (any AlarmNotifying)? = nil,
                log: @escaping @Sendable (String) -> Void = { _ in },
                makeChallenge: @escaping @MainActor () -> AlarmChallenge) {
        self.errors = errors
        self.notifier = notifier
        self.log = log
        self.settings = settings
        self.history = history
        self.scheduler = scheduler
        self.clock = clock
        self.makeChallenge = makeChallenge
    }

    /// Schedules each alarm that is on and cancels the others. Schedules nothing if permission is refused.
    /// An alarm with a pending challenge is not changed. It rings now, or a follow-up will ring it, and
    /// a new schedule would cancel that.
    /// Calls queue: AlarmKit refuses an overlapping request for one alarm, and the app starts and the list opens at once.
    public func scheduleAll() async { await serialized { await $0.scheduleAllNow() } }

    private func serialized<T: Sendable>(_ body: @escaping @MainActor (AlarmCoordinator) async -> T) async -> T {
        let earlier = scheduleAllTail
        let task = Task {
            await earlier?.value
            return await body(self)
        }
        scheduleAllTail = Task { _ = await task.value }
        return await task.value
    }

    /// The problem of each alarm that is on and may not ring: permission off, or the system does not hold its schedule.
    /// An alarm with a pending challenge has its follow-up and is not checked. Each problem is notified once, until it clears.
    public func check() async -> [UUID: AlarmProblem] {
        await serialized { await $0.checkNow() }
    }

    private func checkNow() async -> [UUID: AlarmProblem] {
        let granted = await scheduler.permissionGranted()
        let pending = settings.pendingAlarmIDs
        var problems: [UUID: AlarmProblem] = [:]
        for alarm in settings.alarms where !pending.contains(alarm.id) {
            guard let next = alarm.nextRing(clock: clock) else { continue }
            if !granted { problems[alarm.id] = .permissionOff }
            else if !(await scheduler.holds(alarm, at: next)) { problems[alarm.id] = .notRegistered }
        }
        let keys = Set(problems.map { "\($0.key.uuidString):\($0.value.rawValue)" })
        let fresh = keys.subtracting(settings.warned)
        settings.warned = keys
        for alarm in settings.alarms {
            if let problem = problems[alarm.id], fresh.contains("\(alarm.id.uuidString):\(problem.rawValue)") {
                await notifier?.warn(alarm: alarm, problem: problem)
            }
        }
        return problems
    }

    /// Rings the alarm in 10 seconds, through its challenge, to check that it works. Nothing if its challenge is pending.
    /// Returns whether a test ring is set.
    @discardableResult
    public func testRing(alarmID: UUID) async -> Bool {
        guard !settings.pendingAlarmIDs.contains(alarmID) else { return false }
        settings.testRings.insert(alarmID)
        syncTestRings()
        // A test id lives only while its follow-up is scheduled.
        if !(await followUp(alarmID, after: Self.testDelay, stage: "alarmTestRing")) {
            settings.testRings.remove(alarmID)
            syncTestRings()
            return false
        }
        return true
    }

    private func syncTestRings() { testRingPending = settings.testRings }

    /// Holds the alarm's rings at `dates` (replacing what it held) and logs whether they were set or moved.
    private func hold(_ id: UUID, at dates: [Date], stage: String) async throws {
        try await scheduler.hold(alarmID: id, at: dates)
        let first = dates.first.map(DiagnosticsLog.stamp) ?? "none", last = dates.last.map(DiagnosticsLog.stamp) ?? "none"
        let moved = heldFirst[id].map { " from=\(DiagnosticsLog.stamp($0))" } ?? ""
        log("rings \(moved.isEmpty ? "set" : "moved") \(Self.short(id)) stage=\(stage) first=\(first) last=\(last) count=\(dates.count)\(moved)")
        heldFirst[id] = dates.first
    }

    private func release(_ id: UUID) async {
        await scheduler.release(alarmID: id)
        settings.heldRings[id] = nil
        if heldFirst.removeValue(forKey: id) != nil { log("rings cleared \(Self.short(id))") }
    }

    /// Holds the backups of the alarm's next occurrence again, if it is on (after its test ring or its met challenge released them).
    private func restoreReRings(_ id: UUID) async {
        if let alarm = settings.alarms.first(where: { $0.id == id }), alarm.isOn, let next = alarm.nextRing(clock: clock) {
            await setReRings(alarm, at: next)
        }
    }

    /// Holds the backups of the alarm's occurrence at `next`, so an unanswered ring comes back with the app stopped.
    private func setReRings(_ alarm: Alarm, at next: Date) async {
        let dates = (1...Self.reRingCount).map { next.addingTimeInterval(Double($0) * Self.reRingStep) }
        do {
            try await hold(alarm.id, at: dates, stage: "alarmReRings")
            var chained = settings.chained
            let kept = chained[alarm.id, default: []].filter { $0 > clock.now.addingTimeInterval(-86_400) && $0 != next }
            chained[alarm.id] = (kept + [next]).suffix(3).map { $0 }
            settings.chained = chained
        } catch { errors.record(error, stage: "alarmReRings") }
    }

    private func setBackup(_ alarm: Alarm) async {
        await notifier?.setBackups(alarmID: alarm.id, AlarmBackup.requests(for: alarm, clock: clock))
    }

    private func scheduleAllNow() async {
        let allowed = await scheduler.requestPermission()
        log("scheduleAll permission=\(allowed)")
        guard allowed else {
            permissionRefused = true
            return
        }
        permissionRefused = false
        let pending = settings.pendingAlarmIDs
        failedIDs.formIntersection(pending)
        // A pending alarm that failed lost its follow-up. Try the follow-up again. Do not change the alarm.
        for id in failedIDs where await followUp(id, after: Self.followUpDelay, stage: "alarmFollowUpRetry") {
            failedIDs.remove(id)
        }
        for alarm in settings.alarms {
            let name = "\(Self.short(alarm.id)) \(alarm.hour):\(String(format: "%02d", alarm.minute)) days=\(alarm.repeatDays.sorted())"
            if pending.contains(alarm.id) {
                log("alarm \(name) skipped pending")
            } else if let next = alarm.nextRing(clock: clock) {
                if await scheduler.holds(alarm, at: next) {
                    log("alarm \(name) held unchanged")
                    await setBackup(alarm)
                    await setReRings(alarm, at: next)
                    continue
                }
                await schedule(alarm, at: next, name: name)
                await setBackup(alarm)
                await setReRings(alarm, at: next)
            } else {
                settings.testRings.remove(alarm.id) // its test follow-up goes with the cancel
                syncTestRings()
                await scheduler.cancel(alarmID: alarm.id)
                await release(alarm.id)
                await notifier?.removeBackup(alarmID: alarm.id)
                log("alarm \(name) cancelled")
            }
        }
        let swept = await scheduler.sweep(keeping: Set(settings.alarms.map(\.id)))
        log("swept \(swept) system alarms outside the app's map")
    }

    /// Schedules once more if the system refuses: the scheduler cancels the old schedule first, so a refusal would lose the alarm.
    private func schedule(_ alarm: Alarm, at next: Date, name: String) async {
        for attempt in 1...2 {
            do {
                try await scheduler.schedule(alarm, at: next)
                log("alarm \(name) scheduled next=\(DiagnosticsLog.stamp(next)) attempt=\(attempt)")
                return
            } catch {
                log("alarm \(name) schedule failed attempt=\(attempt) error=\(error)")
                if attempt == 2 { failed(alarm.id, stage: "alarmSchedule", error) }
            }
        }
    }

    private func failed(_ id: UUID, stage: String, _ error: Error) {
        failedIDs.insert(id)
        errors.record(error, stage: stage)
    }

    /// Schedules the follow-up, and tries once more if the system refuses. False (and the alarm is marked failed) if it
    /// refuses twice.
    /// One request per alarm at a time: AlarmKit refuses an overlapping one. A later request waits, then sets its own date.
    private func followUp(_ id: UUID, after delay: TimeInterval, stage: String, started: Int? = nil) async -> Bool {
        let earlier = followUpTail[id]
        let started = started ?? generation // the caller's start: a met() since then drops the request
        let task = Task {
            await earlier?.value
            guard await self.generation == started else { return false }
            return await self.requestFollowUp(id, after: delay, stage: stage)
        }
        followUpTail[id] = Task { _ = await task.value }
        return await task.value
    }

    private func requestFollowUp(_ id: UUID, after delay: TimeInterval, stage: String) async -> Bool {
        for attempt in 1...2 {
            let first = clock.now.addingTimeInterval(delay)
            do {
                let dates = (0...Self.reRingCount).map { first.addingTimeInterval(Double($0) * Self.reRingStep) }
                try await hold(id, at: dates, stage: stage)
                settings.heldRings[id] = dates
                return true
            } catch {
                log("rings refused \(Self.short(id)) stage=\(stage) attempt=\(attempt)")
                errors.record(error, stage: stage)
                if attempt == 2 { failedIDs.insert(id) }
            }
        }
        return false
    }

    /// Deletes the alarm and its system schedule. Throws `AlarmLocked` while its challenge is pending.
    public func delete(_ id: UUID) async throws {
        try settings.delete(id)
        await scheduler.cancel(alarmID: id)
        await release(id)
        await notifier?.removeBackup(alarmID: id)
    }

    /// The alarms rang. Alarms that already ring or are pending (a follow-up, also after the app stopped) keep
    /// their challenge and history record. New alarms join them.
    /// `begun` runs once the challenge exists, before the rings are held: the first card does not wait on the system.
    public func ring(_ alarmIDs: [UUID], begun: (() -> Void)? = nil) async {
        log("ring \(alarmIDs.map(Self.short).joined(separator: ","))")
        let pending = settings.pendingAlarmIDs
        takeSoundedRings(sounding: alarmIDs) // before the holds below replace the dates
        // A ring from a challenge that was met is stale (the system reports an alarm as ringing late): it starts nothing.
        let wanted = alarmIDs.filter { settings.testRings.contains($0) || pending.contains($0) || !metAlready($0) }
        for id in Set(alarmIDs).subtracting(wanted) { await scheduler.stopRinging(alarmID: id) } // still alerting after its challenge was met
        let alarmIDs = wanted
        let tests = Set(alarmIDs.filter(settings.testRings.contains))
        var ended: Set<UUID> = [] // test rings whose Stop came during the follow-up: they are over, not real rings
        let real = alarmIDs.filter { !tests.contains($0) }
        if !real.isEmpty { snoozed = false; open(real); begin(); begun?() }
        for id in alarmIDs {
            _ = await followUp(id, after: Self.followUpDelay, stage: "alarmFollowUpRing")
            if tests.contains(id), !settings.testRings.contains(id) { ended.insert(id); continue }
            // This ring's backup is not wanted. A repeating alarm gets the next one.
            guard !settings.testRings.contains(id) else { continue } // a test ring leaves the backup alone
            await notifier?.removeBackup(alarmID: id)
            if let alarm = settings.alarms.first(where: { $0.id == id }), !alarm.repeatDays.isEmpty { await setBackup(alarm) }
        }
        let rung = tests.subtracting(ended) // a test ring opens once its follow-up is held and its Stop did not end it
        guard !rung.isEmpty else { return }
        snoozed = false
        open(Array(rung))
        begin()
        begun?()
    }

    /// The alarm's latest ring has its challenge met already.
    private func metAlready(_ id: UUID) -> Bool {
        guard let alarm = settings.alarms.first(where: { $0.id == id }), let rang = alarm.latestRing(clock: clock) else { return false }
        return history.rings.contains { $0.alarmID == id && ($0.stoppedAt ?? .distantPast) >= rang }
    }

    /// The app opened while a challenge is not met (Stop, a tap on the alert, or any other opening). The pending
    /// alarms' challenge and record come back, and a snooze stays. Nothing is scheduled. The follow-up is set.
    public func resume() {
        log("resume")
        open([])
        begin()
    }

    /// The cards are about to show. The next first card restarts the minute, and the challenge exists.
    private func begin() {
        awaitingFirstCard = true
        guard challenge == nil else { return }
        let challenge = makeChallenge()
        if let needed = settings.cardsNeeded {
            challenge.resume(needed: needed, snoozes: rings.values.map(\.snoozes).max() ?? 0)
        } else if !settings.pendingAlarmIDs.isEmpty, settings.pendingAlarmIDs.isSubset(of: settings.testRings) {
            challenge.resume(needed: ChallengeProgress.testCount, snoozes: 0) // a test ring is met by one right card
        }
        settings.cardsNeeded = challenge.needed
        challenge.onAnswer = { [weak self] correct in await self?.answered(correct: correct) }
        self.challenge = challenge
    }

    /// The system Stop was pressed (its intent). On a real ring it is a snooze that does not open the app; on a test ring it ends the test.
    /// The alarm comes back 9 minutes later unless the challenge is met. The cards are added when it rings again, not now.
    /// The app can miss a ring (it was stopped), so this method locks the alarm and opens its record.
    /// An alarm that is off or deleted has no challenge. An alarm whose latest ring was
    /// already met has no challenge also (a late Stop after the cards were answered).
    public func stopped(alarmID: UUID) async {
        log("stopped \(Self.short(alarmID))")
        if settings.testRings.contains(alarmID) { return await endTestRing(alarmID) } // the owner's call: Stop ends a test
        guard let alarm = settings.alarms.first(where: { $0.id == alarmID }), alarm.isOn else { return }
        if metAlready(alarmID) { return }
        takeSoundedRings() // held rings that sounded unseen: the hold below replaces their dates
        let started = generation
        _ = await followUp(alarmID, after: Self.snoozeDelay, stage: "alarmFollowUpStop", started: started)
        guard generation == started else { return } // met() ran meanwhile: nothing stays pending
        open([alarmID])
        snoozed = true // the cards, when the alert is tapped, leave the 9 minutes alone until an answer
    }

    /// The system Stop on a test ring ends that ring only: no snooze, no cards owed, no follow-up.
    private func endTestRing(_ id: UUID) async {
        generation += 1 // a follow-up or snooze started before this does nothing after it
        if var ring = rings[id] ?? history.rings.last(where: { $0.alarmID == id && $0.stoppedAt == nil }) {
            ring.stoppedAt = clock.now
            history.save(ring)
        }
        rings[id] = nil
        settings.finishRing([id])
        syncTestRings()
        await scheduler.stopRinging(alarmID: id)
        await followUpTail[id]?.value
        await release(id)
        await restoreReRings(id)
        if rings.isEmpty { challenge = nil; settings.cardsNeeded = nil; snoozed = false }
    }

    /// Counts each held ring of a pending alarm whose time has passed, once (the app may have been away), and drops its date.
    /// A ring sounding now (`sounding`) counts even if the clock is a little behind. `open` adds the cards.
    private func takeSoundedRings(sounding: [UUID] = []) {
        for (id, dates) in settings.heldRings where settings.pendingAlarmIDs.contains(id) && !settings.testRings.contains(id) {
            var due = dates.filter { $0 <= clock.now }
            if due.isEmpty, sounding.contains(id), let first = dates.first { due = [first] }
            guard !due.isEmpty else { continue }
            settings.heldRings[id] = dates.filter { !due.contains($0) }
            missedReRings[id, default: 0] += due.count
        }
    }

    /// Counts a ring that sounded again on these rings and adds the cards. If there is no challenge, only the saved count increases.
    private func addCards(_ ids: [UUID]) {
        guard !ids.isEmpty else { return }
        for id in ids {
            rings[id]?.snoozes += 1
            save(id)
        }
        if let challenge {
            challenge.snooze()
            settings.cardsNeeded = challenge.needed
        } else {
            settings.cardsNeeded = (settings.cardsNeeded ?? ChallengeProgress.baseCount) + ChallengeProgress.cardsPerSnooze
        }
    }

    /// Locks the alarms and keeps one history record for each ring: the open record of a pending
    /// alarm, or else a new one. Each pending alarm (left by a stopped app) joins the ringing alarms. There is one
    /// challenge and one saved count, and meeting the challenge ends all of them.
    /// A ring with no record yet that has a chain re-ring already due rang unanswered with the app away: each such re-ring
    /// sounded again and adds cards. A ring with a record counts its held rings from their saved dates (`takeSoundedRings`), once each.
    @discardableResult
    private func open(_ ids: [UUID]) -> [UUID] {
        takeSoundedRings()
        let pending = settings.pendingAlarmIDs
        // An occurrence inside its chain window that the app never saw ring and no answer met is owed too (its held chain rings on).
        // Not while a test ring is pending: that challenge must not end a real alarm.
        let window = Double(Self.reRingCount + 1) * Self.reRingStep
        let chained = settings.chained // an occurrence counts as rung only if its chain was held before it
        let unseen = settings.testRings.isEmpty ? settings.alarms.filter { alarm in
            alarm.isOn && !ids.contains(alarm.id) && !pending.contains(alarm.id) && !metAlready(alarm.id)
                && alarm.latestRing(clock: clock).map { rang in
                    clock.now.timeIntervalSince(rang) < window && chained[alarm.id]?.contains { abs($0.timeIntervalSince(rang)) < 1 } == true
                } == true
        }.map(\.id) : []
        let ids = ids + pending.union(unseen).subtracting(ids).sorted { $0.uuidString < $1.uuidString }
        for id in ids where rings[id] == nil {
            let resumed = pending.contains(id) ? history.rings.last { $0.alarmID == id && $0.stoppedAt == nil } : nil
            let ring = resumed ?? AlarmHistory.Ring(alarmID: id, rangAt: clock.now)
            rings[id] = ring
            if resumed == nil {
                history.save(ring)
                if !settings.testRings.contains(id), let alarm = settings.alarms.first(where: { $0.id == id }),
                   let rang = alarm.latestRing(clock: clock) {
                    let elapsed = clock.now.timeIntervalSince(rang)
                    // Only a ring the chain could have followed: a real ring is opened within its hour.
                    let due = elapsed < Double(Self.reRingCount + 1) * Self.reRingStep ? Int(elapsed / Self.reRingStep) : 0
                    if due > 0 { missedReRings[id] = due }
                }
            }
        }
        settings.markPending(ids)
        let counted = missedReRings
        missedReRings = [:]
        for n in 1...max(1, counted.values.max() ?? 1) where counted.values.contains(where: { $0 >= n }) {
            addCards(counted.filter { $0.value >= n }.map(\.key))
        }
        return ids.filter { !settings.testRings.contains($0) }
    }

    /// Silences each ringing alarm until `delay` from now. An alarm whose follow-up the system refuses keeps
    /// ringing. If it is silenced, the ring ends and nothing brings it back. Returns the silenced alarms.
    private func silence(for delay: TimeInterval, stage: String, started: Int) async -> [UUID] {
        var silenced: [UUID] = []
        for id in rings.keys {
            guard await followUp(id, after: delay, stage: stage, started: started) else { continue }
            await scheduler.stopRinging(alarmID: id)
            log("silenced \(Self.short(id)) stage=\(stage)")
            silenced.append(id)
        }
        return silenced
    }

    /// Snooze: each ringing alarm is silenced for 9 minutes. The cards are added if it rings again.
    public func snooze() async {
        guard challenge != nil else { return }
        let started = generation
        let silenced = await silence(for: Self.snoozeDelay, stage: "alarmFollowUpSnooze", started: started)
        guard !silenced.isEmpty, generation == started else { return }
        snoozed = true
    }

    /// The cards are on screen, or one was just answered. The alarm is silent and rings again one minute after
    /// the last answer unless the challenge is met. An answer ends a snooze.
    /// A call while one runs joins it: two overlapping silences of one alarm make AlarmKit refuse the second.
    public func attend() async {
        guard challenge != nil else { return }
        snoozed = false
        if let running = attending { return await running.value }
        let started = generation // taken now: the task starts later, maybe after met()
        let task = Task { _ = await self.silence(for: Self.followUpDelay, stage: "alarmFollowUpAttend", started: started) }
        attending = task
        await task.value
        attending = nil
    }

    /// A card is on screen. The first card after the cards open (a ring, Answer, Stop or any opening) restarts the
    /// minute. Time to launch or unlock does not count. If a Stop opened the cards, the 9-minute snooze stays
    /// until an answer.
    public func cardShown() async {
        guard challenge != nil, awaitingFirstCard else { return }
        awaitingFirstCard = false
        log("firstCard snoozed=\(snoozed)")
        if !snoozed { await attend() }
    }

    /// The cards closed before the challenge was met. The alarm rings again one minute later, unless snoozed.
    public func leave() async {
        guard challenge != nil, !snoozed else { return }
        let started = generation
        for id in rings.keys {
            _ = await followUp(id, after: Self.followUpDelay, stage: "alarmFollowUpLeave", started: started)
        }
    }

    private func answered(correct: Bool) async {
        for id in rings.keys {
            rings[id]?.cardsAnswered += 1
            if correct { rings[id]?.cardsRight += 1 }
            save(id)
        }
        if let challenge { settings.cardsNeeded = challenge.needed }
        if challenge?.isMet == true { await met() } else { await attend() }
    }

    /// The first 8 characters of an alarm's id. This is enough to identify alarms in the log.
    private static func short(_ id: UUID) -> String { String(id.uuidString.prefix(8)) }

    private func save(_ id: UUID) {
        if let ring = rings[id] { history.save(ring) }
    }

    /// The challenge is met. Each ringing alarm stops and unlocks, and the follow-ups are cancelled last.
    private func met() async {
        log("met")
        challenge = nil
        generation += 1 // first: no follow-up or snooze started before this does anything after it
        let ids = Array(rings.keys)
        for id in ids {
            rings[id]?.stoppedAt = clock.now
            save(id)
            await scheduler.stopRinging(alarmID: id)
        }
        settings.finishRing(ids)
        syncTestRings()
        failedIDs.subtract(ids)
        for id in ids {
            if settings.alarms.first(where: { $0.id == id })?.isOn == false { await scheduler.cancel(alarmID: id) }
        }
        for id in ids {
            await followUpTail[id]?.value // a request still in flight must land before it is cancelled
            await release(id)
            await restoreReRings(id) // a repeating alarm (or one with a test ring) holds the backups of its next ring
        }
        rings = [:]
        snoozed = false
    }
}
