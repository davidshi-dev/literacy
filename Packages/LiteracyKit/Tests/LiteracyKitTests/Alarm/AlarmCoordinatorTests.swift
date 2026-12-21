import Foundation
import Testing
@testable import LiteracyKit

struct Refused: Error {}

/// Records every call, in order.
actor FakeAlarmScheduler: AlarmScheduling {
    var allowed = true
    var refuses = false
    private(set) var calls: [String] = []
    /// The rings held for each alarm, soonest first; `rings` is the next ring of those with one set after a ring (not just the backups).
    private(set) var reRings: [UUID: [Date]] = [:]
    var rings: [UUID: Date] { reRings.filter { $0.value.count > AlarmCoordinator.reRingCount }.compactMapValues(\.first) }
    /// Called as a follow-up is scheduled; what it returns is kept in `atFollowUp`.
    var observe: (@Sendable () -> String)?
    private(set) var atFollowUp: [String] = []
    /// Like AlarmKit: a follow-up request that starts while another for the same alarm is in flight is refused.
    var refusesOverlap = false
    private var inFlight: Set<UUID> = []
    /// A follow-up request stays in flight until a cancel arrives (or a bounded wait) before it lands.
    var slowFollowUp = false
    /// Silencing takes a while, as a real alarm's does.
    var slowStop = false

    func setAllowed(_ value: Bool) { allowed = value }
    func setRefusesOverlap(_ value: Bool) { refusesOverlap = value }
    func setSlowStop(_ value: Bool) { slowStop = value }
    func setSlowFollowUp(_ value: Bool) { slowFollowUp = value }
    func setRefuses(_ value: Bool) { refuses = value }
    func setObserve(_ value: @escaping @Sendable () -> String) { observe = value }
    func requestPermission() async -> Bool { allowed }
    private(set) var checkedOnMain: [Bool] = []
    func permissionGranted() async -> Bool { checkedOnMain.append(pthread_main_np() != 0); return allowed }
    func forget(_ id: UUID) { held[id] = nil }
    /// Like AlarmKit: a schedule that starts while another is in flight is refused.
    var refusesOverlappingSchedule = false
    private var scheduling = false
    /// The next this many schedules are refused.
    var refuseSchedules = 0
    private(set) var scheduled: Set<UUID> = []
    private var held: [UUID: Alarm] = [:]
    func holds(_ alarm: Alarm, at next: Date) async -> Bool { held[alarm.id] == alarm }
    func setRefusesOverlappingSchedule(_ value: Bool) { refusesOverlappingSchedule = value }
    func setRefuseSchedules(_ value: Int) { refuseSchedules = value }
    func schedule(_ alarm: Alarm, at next: Date) async throws {
        if refuses { throw Refused() }
        if refuseSchedules > 0 { refuseSchedules -= 1; throw Refused() }
        if refusesOverlappingSchedule {
            if scheduling { throw Refused() }
            scheduling = true
            defer { scheduling = false }
            await Task.yield()
            await Task.yield()
        }
        scheduled.insert(alarm.id)
        held[alarm.id] = alarm
        calls.append("schedule \(alarm.id)")
    }
    func cancel(alarmID: UUID) async { calls.append("cancel \(alarmID)") }
    private(set) var followUpStarts = 0
    /// The next follow-up request waits (after it started) until `release()`.
    private var gate: CheckedContinuation<Void, Never>?
    private var holdNext = false
    func holdNextFollowUp() { holdNext = true }
    func release() { gate?.resume(); gate = nil }
    /// A hold of one more than the backups is a ring's next ring (followed up); the backups alone are only stored.
    func hold(alarmID: UUID, at dates: [Date]) async throws {
        guard dates.count > AlarmCoordinator.reRingCount else { reRings[alarmID] = dates; return }
        followUpStarts += 1
        if holdNext { holdNext = false; await withCheckedContinuation { gate = $0 } }
        if refuses { throw Refused() }
        if refusesOverlap {
            if !inFlight.insert(alarmID).inserted { throw Refused() }
            defer { inFlight.remove(alarmID) }
            await Task.yield()
            await Task.yield()
        }
        if slowFollowUp { let seen = calls.count; for _ in 0..<2000 where !calls.dropFirst(seen).contains(where: { $0.hasPrefix("release") }) { await Task.yield() } }
        calls.append("followUp \(alarmID)")
        if let observe { atFollowUp.append(observe()) }
        reRings[alarmID] = dates
    }
    func release(alarmID: UUID) async {
        if reRings[alarmID] != nil { calls.append("release \(alarmID)") }
        reRings[alarmID] = nil
    }
    private(set) var sweptKeeping: [Set<UUID>] = []
    func sweep(keeping alarmIDs: Set<UUID>) async -> Int { sweptKeeping.append(alarmIDs); return 2 }
    func stopRinging(alarmID: UUID) async {
        if slowStop { for _ in 0..<100 { await Task.yield() } }
        calls.append("stop \(alarmID)")
    }
}

actor FakeAlarmNotifier: AlarmNotifying {
    private(set) var calls: [String] = []
    private(set) var backups: [UUID: Date] = [:]
    private(set) var all: [UUID: [AlarmBackup]] = [:]
    func warn(alarm: Alarm, problem: AlarmProblem) { calls.append("warn \(alarm.id) \(problem.rawValue)") }
    func setBackups(alarmID: UUID, _ list: [AlarmBackup]) {
        if list.isEmpty { backups[alarmID] = nil; calls.append("remove \(alarmID)"); return }
        backups[alarmID] = list.map(\.date).min(); all[alarmID] = list; calls.append("backup \(alarmID)")
    }
    func removeBackup(alarmID: UUID) { backups[alarmID] = nil; calls.append("remove \(alarmID)") }
    func requestPermission() async -> Bool { true }
    func permissionGranted() async -> Bool { true }
}

@MainActor
struct AlarmCoordinatorTests {
    let suite = ScratchDefaults.suite("AlarmCoordinatorTests")
    let clock = FakeWallClock()
    let scheduler = FakeAlarmScheduler()
    let notifier = FakeAlarmNotifier()
    let store: VocabularyStore
    let dictionary = StubDictionary(common: PracticeSessionTests.numbers.map { Words.token($0.0, $0.1, $0.1, [$0.2]) })
    var settings: AlarmSettings { AlarmSettings(defaults: UserDefaults(suiteName: suite)!) }
    var history: AlarmHistory { AlarmHistory(defaults: UserDefaults(suiteName: suite)!) }

    let errorLog = ErrorLog()

    init() throws { store = try VocabularyStore.inMemory() }

    func coordinator() -> AlarmCoordinator {
        let store = store, clock = clock, dictionary = dictionary
        return AlarmCoordinator(settings: settings, history: history, scheduler: scheduler, clock: clock,
                                errors: errorLog.reporter, notifier: notifier) {
            AlarmChallenge(store: store, language: SimplifiedChinese(dictionary: dictionary), errors: .test, clock: clock, shuffle: { $0.sorted() })
        }
    }

    func startRing(_ coordinator: AlarmCoordinator, _ ids: [UUID]) async -> AlarmChallenge {
        await coordinator.ring(ids)
        let challenge = coordinator.challenge!
        await challenge.start()
        return challenge
    }

    @Test func scheduleSetsSixReRingsTenMinutesApartAndTheyStayHeldUntilTheChallengeIsMet() async throws {
        let alarm = Alarm(hour: 7, minute: 0)
        settings.add(alarm)
        let coordinator = coordinator()
        await coordinator.scheduleAll()
        let next = try #require(alarm.nextRing(clock: clock))
        let expected = (1...6).map { next.addingTimeInterval(Double($0) * 600) }
        #expect(await scheduler.reRings[alarm.id] == expected)
        let challenge = await startRing(coordinator, [alarm.id])
        let held = try #require(await scheduler.reRings[alarm.id])
        #expect(held.count == 7 && held.first == clock.now.addingTimeInterval(60), "the next ring and 6 backups, a step apart")
        #expect(zip(held, held.dropFirst()).allSatisfy { $1.timeIntervalSince($0) == AlarmCoordinator.reRingStep })
        await coordinator.cardShown()
        #expect(await scheduler.reRings[alarm.id]?.count == 7, "opening the cards releases nothing")
        for _ in 0..<5 { await answer(challenge, right: true) }
        #expect(await scheduler.reRings[alarm.id] == nil, "only meeting the challenge clears them")
    }

    @Test func reRingsThatRangUnansweredWithTheAppAwayCountAsSnoozesWhenTheCardsOpen() async throws {
        let alarm = Alarm(hour: 7, minute: 0)
        settings.add(alarm)
        let coordinator = coordinator()
        await coordinator.scheduleAll()
        clock.now = try #require(alarm.nextRing(clock: clock)).addingTimeInterval(25 * 60 + 5) // the 2nd re-ring rang
        await coordinator.ring([alarm.id])
        #expect(history.rings.last?.snoozes == 2)
        #expect(coordinator.challenge?.needed == ChallengeProgress.baseCount + 2 * ChallengeProgress.cardsPerSnooze)
    }

    @Test func theFirstCardAfterAMissedReRingStillSilencesTheRing() async throws {
        let alarm = Alarm(hour: 7, minute: 0)
        settings.add(alarm)
        let coordinator = coordinator()
        await coordinator.scheduleAll()
        clock.now = try #require(alarm.nextRing(clock: clock)).addingTimeInterval(25 * 60 + 5)
        await coordinator.ring([alarm.id])
        await coordinator.cardShown()
        #expect(await scheduler.calls.contains("stop \(alarm.id)"), "the first card silences the ring")
    }

    @Test func aRingOpenedAtOnceCountsNoSnooze() async throws {
        let alarm = Alarm(hour: 7, minute: 0)
        settings.add(alarm)
        let coordinator = coordinator()
        await coordinator.scheduleAll()
        clock.now = try #require(alarm.nextRing(clock: clock)).addingTimeInterval(2)
        await coordinator.ring([alarm.id])
        #expect(history.rings.last?.snoozes == 0)
    }

    @Test func checkNamesEachOnAlarmThatMayNotRingAndWarnsOnceUntilItClears() async throws {
        let ok = Alarm(hour: 7, minute: 0, repeatDays: [2]), lost = Alarm(hour: 8, minute: 0, repeatDays: [2])
        let off = Alarm(hour: 9, minute: 0, repeatDays: [2], isOn: false)
        [ok, lost, off].forEach(settings.add)
        let coordinator = coordinator()
        await coordinator.scheduleAll()
        await scheduler.forget(lost.id)
        #expect(await coordinator.check() == [lost.id: .notRegistered])
        _ = await coordinator.check()
        #expect(await notifier.calls.filter { $0.hasPrefix("warn") } == ["warn \(lost.id) notRegistered"])
        await coordinator.scheduleAll()
        #expect(await coordinator.check().isEmpty)
        await scheduler.forget(lost.id)
        _ = await coordinator.check()
        #expect(await notifier.calls.filter { $0.hasPrefix("warn") }.count == 2)
        await scheduler.setAllowed(false)
        #expect(await coordinator.check() == [ok.id: .permissionOff, lost.id: .permissionOff])
        #expect(await scheduler.checkedOnMain.allSatisfy { !$0 })
    }

    @Test func aRefusedTestFollowUpLeavesNoTestIDSoTheNextRealRingIsReal() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()
        await scheduler.setRefuses(true)
        await coordinator.testRing(alarmID: alarm.id)
        #expect(settings.testRings.isEmpty)
        await scheduler.setRefuses(false)
        let challenge = await startRing(coordinator, [alarm.id])
        #expect(challenge.needed == 5)
    }

    @Test func theTestRingIsPendingFromTheTapUntilItIsStoppedAndNeverWhenItFails() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()
        await scheduler.setRefuses(true)
        #expect(await coordinator.testRing(alarmID: alarm.id) == false)
        #expect(coordinator.testRingPending.isEmpty, "a refused test ring is never pending")
        await scheduler.setRefuses(false)
        #expect(await coordinator.testRing(alarmID: alarm.id))
        #expect(coordinator.testRingPending == [alarm.id])
        _ = await startRing(coordinator, [alarm.id])
        #expect(coordinator.testRingPending == [alarm.id])
        await coordinator.stopped(alarmID: alarm.id)
        #expect(coordinator.testRingPending.isEmpty, "the system Stop ends it")
    }

    @Test func aTestFollowUpCancelledBeforeItRingsLeavesNoTestID() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2], isOn: false)
        settings.add(alarm)
        let coordinator = coordinator()
        await coordinator.testRing(alarmID: alarm.id)
        await coordinator.scheduleAll()   // off: its schedule and follow-up are cancelled
        #expect(settings.testRings.isEmpty)
    }

    @Test func aStopDuringATestRingsFollowUpEndsItAndNeverBecomesARealRing() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()
        await coordinator.scheduleAll()
        await coordinator.testRing(alarmID: alarm.id)
        await scheduler.holdNextFollowUp()   // the ring's follow-up stays in flight
        let ring = Task { await coordinator.ring([alarm.id]) }
        for _ in 0..<1000 where await scheduler.followUpStarts < 2 { await Task.yield() }   // the ring's request is in flight
        #expect(await scheduler.followUpStarts == 2)
        let stop = Task { await coordinator.stopped(alarmID: alarm.id) }
        for _ in 0..<50 { await Task.yield() }   // the Stop has ended the test while the request is still held
        await scheduler.release()
        await stop.value
        await ring.value
        #expect(coordinator.challenge == nil && settings.pendingAlarmIDs.isEmpty && settings.cardsNeeded == nil)
        #expect(await scheduler.rings[alarm.id] == nil, "no re-ring")
        #expect(!(await notifier.calls.contains("remove \(alarm.id)")), "the backup stays")
    }

    @Test func eachScheduleSetsABackupAMinuteLaterAndCancelAndRingRemoveIt() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()
        await coordinator.scheduleAll()
        let next = try #require(alarm.nextRing(clock: clock))
        #expect(await notifier.backups[alarm.id] == next.addingTimeInterval(60))
        await coordinator.ring([alarm.id])
        // a repeating alarm gets its next backup after the ring
        #expect(await notifier.calls.suffix(2) == ["remove \(alarm.id)", "backup \(alarm.id)"])
        let once = Alarm(hour: 6, minute: 0)
        settings.add(once)
        await coordinator.scheduleAll()
        try settings.setOn(once.id, false)
        await coordinator.scheduleAll()
        #expect(await notifier.backups[once.id] == nil)
        let gone = Alarm(hour: 5, minute: 0, repeatDays: [3])
        settings.add(gone)
        await coordinator.scheduleAll()
        #expect(await notifier.backups[gone.id] != nil)
        try await coordinator.delete(gone.id)
        #expect(await notifier.backups[gone.id] == nil)
    }

    @Test(arguments: [(7, 0), (23, 59)]) func aRepeatingAlarmHasOneDatedBackupPerRepeatDayAndRingReplacesOnlyItsOwn(hour: Int, minute: Int) async throws {
        let alarm = Alarm(hour: hour, minute: minute, repeatDays: [2, 4])
        settings.add(alarm)
        let coordinator = coordinator()
        await coordinator.scheduleAll()
        let before = try #require(await notifier.all[alarm.id])
        #expect(before.count == 2 && Set(before.map(\.id)).count == 2)
        let ring = try #require(alarm.nextRing(clock: clock))
        clock.now = ring
        await coordinator.ring([alarm.id])
        let after = try #require(await notifier.all[alarm.id])
        let started = before.first { $0.date == ring.addingTimeInterval(60) }!
        let other = before.first { $0 != started }!
        #expect(after.count == 2 && after.contains(other), "the other repeat day keeps its backup")
        let next = try #require(after.first { $0.id == started.id })
        #expect(next.date == ring.addingTimeInterval(7 * 24 * 3600 + 60), "\(hour):\(minute): a week later, not a minute")
        let c = clock.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: next.date)
        #expect(next.components == c && c.day != nil, "a full date, so it cannot match today again")
    }

    @Test func aOneTimeAlarmStaysOnWithItsBackupAfterItsTestRingIsMet() async throws {
        let alarm = Alarm(hour: 7, minute: 0)
        settings.add(alarm)
        let coordinator = coordinator()
        await coordinator.scheduleAll()
        let backup = await notifier.backups[alarm.id]
        await coordinator.testRing(alarmID: alarm.id)
        let challenge = await startRing(coordinator, [alarm.id])
        await answer(challenge, right: true)
        #expect(coordinator.challenge == nil)
        #expect(settings.alarms.first?.isOn == true && settings.testRings.isEmpty)
        #expect(await notifier.backups[alarm.id] == backup && backup != nil)
        #expect(!(await scheduler.calls.contains("cancel \(alarm.id)")))
    }

    @Test func aTestRingFollowsUpIn10SecondsAndOneRightAnswerStopsIt() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()
        await coordinator.testRing(alarmID: alarm.id)
        #expect(await scheduler.rings[alarm.id] == clock.now.addingTimeInterval(10))
        let challenge = await startRing(coordinator, [alarm.id])
        #expect(challenge.needed == 1 && settings.lockReason(for: alarm.id) != nil)
        await answer(challenge, right: true)
        #expect(coordinator.challenge == nil && settings.lockReason(for: alarm.id) == nil)
        #expect(await scheduler.reRings[alarm.id]?.count == AlarmCoordinator.reRingCount, "the alarm's own backups are back")
    }

    @Test func overlappingFollowUpsForOneAlarmAreNotRefusedAndTheLaterDateStands() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()
        _ = await startRing(coordinator, [alarm.id])
        await scheduler.setRefusesOverlap(true)
        async let first: Void = coordinator.attend()
        async let second: Void = coordinator.attend()
        _ = await (first, second)
        #expect(try await errorLog.recorded().isEmpty)
        #expect(coordinator.failedIDs.isEmpty)
        #expect(await scheduler.rings[alarm.id] == clock.now.addingTimeInterval(60))
    }

    @Test func twoAttendsAtOnceSilenceTheAlarmOnce() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()
        _ = await startRing(coordinator, [alarm.id])
        await scheduler.setSlowStop(true)
        async let first: Void = coordinator.attend()
        async let second: Void = coordinator.attend()
        _ = await (first, second)
        #expect(await scheduler.calls.filter { $0 == "stop \(alarm.id)" }.count == 1)
    }

    @Test func latencyTheFirstCardDoesNotWaitOnHoldingTheRings() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()
        await scheduler.holdNextFollowUp()   // the system is slow to hold the rings
        var begunBeforeHold = false
        let ring = Task { await coordinator.ring([alarm.id]) { begunBeforeHold = true } }
        for _ in 0..<1000 where await scheduler.followUpStarts < 1 { await Task.yield() }
        #expect(begunBeforeHold && coordinator.challenge != nil && settings.lockReason(for: alarm.id) != nil, "the cards can start while the hold is in flight")
        #expect(await scheduler.rings[alarm.id] == nil)
        await scheduler.release()
        await ring.value
        #expect(await scheduler.rings[alarm.id] == clock.now.addingTimeInterval(60))
    }

    @Test func deletingAnAlarmRemovesItsSystemScheduleButAPendingOneStays() async throws {
        let (gone, ringing) = (Alarm(hour: 7, minute: 0), Alarm(hour: 8, minute: 0))
        settings.add(gone)
        settings.add(ringing)
        let coordinator = coordinator()
        await coordinator.ring([ringing.id])
        try await coordinator.delete(gone.id)
        #expect(settings.alarms.map(\.id) == [ringing.id])
        #expect(await scheduler.calls.last == "cancel \(gone.id)")
        await #expect(throws: AlarmLocked.self) { try await coordinator.delete(ringing.id) }
        let calls = await scheduler.calls
        #expect(settings.alarms.count == 1 && !calls.contains("cancel \(ringing.id)"))
    }

    @Test func stoppingWithoutTheChallengeIsASnooze() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()
        await coordinator.ring([alarm.id])
        clock.now += 30
        await coordinator.stopped(alarmID: alarm.id)
        #expect(await scheduler.rings[alarm.id] == clock.now.addingTimeInterval(9 * 60))
        #expect(settings.lockReason(for: alarm.id) != nil && coordinator.challenge != nil)
        #expect(coordinator.challenge?.needed == 5 && coordinator.challenge?.snoozes == 0, "a Stop adds no cards")
        #expect(history.rings.first?.snoozes == 0)
        await coordinator.leave()
        #expect(await scheduler.rings[alarm.id] == clock.now.addingTimeInterval(9 * 60), "closing the cards keeps the snooze")
    }

    @Test func theAlarmIsSilentWhileAnsweringAndRingsAMinuteAfterTheLastAnswerOrClosing() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()
        let challenge = await startRing(coordinator, [alarm.id])
        clock.now += 10
        await coordinator.attend()   // the cards open
        #expect(await scheduler.calls.suffix(2) == ["followUp \(alarm.id)", "stop \(alarm.id)"], "follow-up first, then silence")
        #expect(await scheduler.rings[alarm.id] == clock.now.addingTimeInterval(60))
        clock.now += 40
        await answer(challenge, right: true)
        #expect(await scheduler.rings[alarm.id] == clock.now.addingTimeInterval(60), "each answer moves the ring on")
        await coordinator.snooze()
        clock.now += 20
        await answer(challenge, right: true)
        #expect(await scheduler.rings[alarm.id] == clock.now.addingTimeInterval(60), "an answer ends the snooze")
        clock.now += 20
        await coordinator.leave()
        #expect(await scheduler.rings[alarm.id] == clock.now.addingTimeInterval(60), "closing rings a minute later")
    }

    // MARK: The minute counts from the first card (Story 2)

    @Test func theMinuteRestartsWhenTheFirstCardIsShownSoASlowStartNeverUsesItUp() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()
        _ = await startRing(coordinator, [alarm.id])
        await coordinator.attend()   // Answer ran: the alarm falls silent at once
        let silencedAt = clock.now
        #expect(await scheduler.rings[alarm.id] == silencedAt.addingTimeInterval(60))
        clock.now += 55   // a slow cold launch or unlock
        await coordinator.cardShown()
        #expect(await scheduler.rings[alarm.id] == clock.now.addingTimeInterval(60), "a full minute from the card, not from Answer")
        #expect(clock.now.addingTimeInterval(60) > silencedAt.addingTimeInterval(60))
    }

    @Test func onlyTheFirstCardOfAnOpeningRestartsTheMinuteAndAnotherRingOrOpeningArmsItAgain() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()
        _ = await startRing(coordinator, [alarm.id])
        await coordinator.cardShown()
        let calls = await scheduler.calls
        clock.now += 20
        await coordinator.cardShown()   // the next card
        #expect(await scheduler.calls == calls, "a later card moves nothing: only an answer does")
        await coordinator.ring([alarm.id])   // Answer pressed again after the cards were closed
        clock.now += 5
        await coordinator.cardShown()
        #expect(await scheduler.rings[alarm.id] == clock.now.addingTimeInterval(60))
        clock.now += 30
        coordinator.resume()   // the app opened plainly
        await coordinator.cardShown()
        #expect(await scheduler.rings[alarm.id] == clock.now.addingTimeInterval(60))
    }

    @Test func theSystemStopOnATestRingEndsTheTestWithNoSnoozeAndNoCardsOwed() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()
        await coordinator.testRing(alarmID: alarm.id)
        _ = await startRing(coordinator, [alarm.id])
        await coordinator.stopped(alarmID: alarm.id)
        #expect(await scheduler.reRings[alarm.id]?.count == AlarmCoordinator.reRingCount, "no ring in 9 minutes, only the backups")
        #expect(coordinator.challenge == nil && settings.cardsNeeded == nil && settings.lockReason(for: alarm.id) == nil)
        #expect(settings.testRings.isEmpty && history.rings.allSatisfy { $0.stoppedAt != nil && $0.snoozes == 0 })
    }

    @Test func aStopEndsOnlyItsOwnTestRingAndALateStopForAMetRingSnoozesNothing() async throws {
        let test = Alarm(hour: 7, minute: 0, repeatDays: [2])
        let real = Alarm(hour: 8, minute: 0, repeatDays: [2])
        settings.add(test); settings.add(real)
        let coordinator = coordinator()
        await coordinator.testRing(alarmID: test.id)
        let challenge = await startRing(coordinator, [test.id, real.id])
        await coordinator.stopped(alarmID: test.id)
        #expect(settings.lockReason(for: real.id) != nil && settings.lockReason(for: test.id) == nil, "the real ring stays locked")
        #expect(coordinator.challenge != nil)
        for _ in 0..<challenge.needed { await answer(challenge, right: true) }
        #expect(coordinator.challenge == nil && settings.lockReason(for: real.id) == nil)
        await coordinator.stopped(alarmID: real.id)   // a late Stop for a ring that was already met
        let followUp = await scheduler.rings[real.id]
        #expect(followUp == nil && settings.lockReason(for: real.id) == nil)
    }

    @Test func showingTheCardsAfterAStopKeepsTheNineMinuteSnoozeUntilAnAnswer() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()   // the app was killed: the Stop intent starts it
        await coordinator.stopped(alarmID: alarm.id)
        let stoppedAt = clock.now
        coordinator.resume()   // and it opens on the cards
        let challenge = try #require(coordinator.challenge)
        #expect(challenge.needed == 5 && challenge.snoozes == 0 && challenge.added == 0, "the Stop added no cards")
        await challenge.start()
        clock.now += 15
        await coordinator.cardShown()
        #expect(await scheduler.rings[alarm.id] == stoppedAt.addingTimeInterval(9 * 60), "the snooze stands while the cards are only open")
        await coordinator.stopped(alarmID: alarm.id)   // a second Stop in this process: still a snooze
        clock.now += 5
        await answer(challenge, right: true)
        #expect(await scheduler.rings[alarm.id] == clock.now.addingTimeInterval(60), "an answer ends the snooze")
    }

    @Test func aChallengeResumedAfterTheAppWasKilledStillCountsTheCardsRingingAgainAdded() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let first = coordinator()
        let challenge = await startRing(first, [alarm.id])
        await first.snooze()
        await first.ring([alarm.id])
        await first.stopped(alarmID: alarm.id)
        await first.ring([alarm.id])
        #expect(challenge.snoozes == 2)
        let second = coordinator()   // killed, then opened by Stop or the alert
        second.resume()
        #expect(second.challenge?.needed == 15)
        #expect(second.challenge?.snoozes == 2, "the open history record holds the snoozes")
    }

    @Test func openingAPendingChallengeResumesItWithoutScheduling() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let first = coordinator()
        let challenge = await startRing(first, [alarm.id])
        await answer(challenge, right: true)
        let recordID = try #require(history.rings.first?.id)
        let second = coordinator()   // killed and opened again
        second.resume()
        #expect(second.challenge?.needed == 4)
        #expect(history.rings.count == 1 && history.rings.first?.id == recordID)
        let calls = await scheduler.calls
        second.resume()
        #expect(await scheduler.calls == calls, "opening schedules nothing: the follow-up is already set")
    }

    @Test func theAlarmLogGetsTheRingTheFollowUpTheFirstCardAndTheStop() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let lines = Stages()
        let (store, clock, dictionary) = (store, clock, dictionary)
        let coordinator = AlarmCoordinator(settings: settings, history: history, scheduler: scheduler, clock: clock,
                                           errors: errorLog.reporter, log: { lines.add($0) }) {
            AlarmChallenge(store: store, language: SimplifiedChinese(dictionary: dictionary), errors: .test, clock: clock, shuffle: { $0.sorted() })
        }
        await coordinator.ring([alarm.id])
        await coordinator.attend()
        await coordinator.cardShown()
        await coordinator.stopped(alarmID: alarm.id)
        let all = lines.all
        let id = String(alarm.id.uuidString.prefix(8))
        #expect(all.contains { $0.hasPrefix("ring ") && $0.contains(id) })
        #expect(all.contains { $0.hasPrefix("rings ") && $0.contains("stage=alarmFollowUpAttend") && $0.contains(id) && $0.contains("first=") })
        #expect(all.contains { $0.hasPrefix("silenced ") && $0.contains(id) })
        #expect(all.contains { $0.hasPrefix("firstCard ") })
        #expect(all.contains { $0.hasPrefix("stopped ") && $0.contains(id) })
    }

    @Test func snoozeMovesTheFollowUpToNineMinutesAndAddsNoCards() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()
        let challenge = await startRing(coordinator, [alarm.id])
        await coordinator.snooze()
        #expect(await scheduler.rings[alarm.id] == clock.now.addingTimeInterval(9 * 60))
        #expect(challenge.needed == 5 && history.rings.first?.snoozes == 0)
    }

    @Test func scheduleAllSweepsTheSystemAlarmsOutsideTheAppsMapAndLogsTheCount() async throws {
        let alarm = Alarm(hour: 7, minute: 0)
        settings.add(alarm)
        await coordinator().scheduleAll()
        #expect(await scheduler.sweptKeeping.last == [alarm.id])
    }

    @Test func anAlarmMovedToAPassedTimeNeverRangSoItJoinsNoChallenge() async throws {
        let other = Alarm(hour: 7, minute: 0, repeatDays: Set(1...7))
        settings.add(other)
        let coordinator = coordinator()
        await coordinator.scheduleAll()
        let rang = try #require(other.nextRing(clock: clock))
        clock.now = rang.addingTimeInterval(30)
        let before = clock.now.addingTimeInterval(-1200)   // its time passed 20 minutes ago, after the other rang; no chain was held for it
        let moved = Alarm(hour: Calendar.current.component(.hour, from: before), minute: Calendar.current.component(.minute, from: before), repeatDays: Set(1...7))
        settings.add(moved)
        coordinator.resume()
        let challenge = try #require(coordinator.challenge)
        #expect(history.rings.map(\.alarmID) == [other.id] && challenge.needed == 5)
    }

    @Test func aMetChallengeReleasesTheHeldRingsOfARingTheAppNeverSawAndHoldsOnlyTheNextOccurrence() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: Set(1...7))
        settings.add(alarm)
        let coordinator = coordinator()
        await coordinator.scheduleAll()   // holds today's 6 backups
        let rang = try #require(alarm.nextRing(clock: clock))
        clock.now = rang.addingTimeInterval(30)   // it rang; the app's started stream missed it, so nothing is pending
        coordinator.resume()
        let challenge = try #require(coordinator.challenge)
        await challenge.start()
        for _ in 0..<5 { await answer(challenge, right: true) }
        let held = try #require(await scheduler.reRings[alarm.id])
        #expect(held.allSatisfy { $0 > rang.addingTimeInterval(3600 * 12) }, "only tomorrow's backups stay: today's would ring every 10 minutes")
        await coordinator.stopped(alarmID: alarm.id)   // a late Stop and a late started report of that occurrence
        await coordinator.ring([alarm.id])
        #expect(await scheduler.reRings[alarm.id] == held && coordinator.challenge == nil, "the occurrence is met: no new chain")
    }

    @Test func meetingTheChallengeStopsTheAlarmUnlocksItAndCancelsTheFollowUpLast() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()
        let challenge = await startRing(coordinator, [alarm.id])
        for _ in 0..<5 {
            #expect(await scheduler.rings[alarm.id] != nil)
            await answer(challenge, right: true)
        }
        let calls = await scheduler.calls
        #expect(calls.last == "release \(alarm.id)")
        #expect(calls.contains("stop \(alarm.id)"))
        #expect(await scheduler.rings[alarm.id] == nil)
        #expect(settings.lockReason(for: alarm.id) == nil && coordinator.challenge == nil)
        let ring = try #require(history.rings.first)
        #expect(ring.stoppedAt == clock.now && ring.cardsAnswered == 5 && ring.cardsRight == 5)
    }

    @Test func aFollowUpStillInFlightWhenTheChallengeIsMetDoesNotSurviveIt() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()
        let challenge = await startRing(coordinator, [alarm.id])
        for _ in 0..<4 { await answer(challenge, right: true) }
        await scheduler.setSlowFollowUp(true)
        async let earlier: Void = coordinator.attend()
        await Task.yield()
        await answer(challenge, right: true)
        _ = await earlier
        #expect(coordinator.challenge == nil)
        #expect(await scheduler.rings[alarm.id] == nil, "no follow-up scheduled before the challenge was met may ring again")
    }

    @Test func anAttendMidwayThroughSilencingTwoAlarmsLeavesNoFollowUpAfterTheChallengeIsMet() async throws {
        let first = Alarm(hour: 7, minute: 0, repeatDays: [2]), second = Alarm(hour: 7, minute: 0, repeatDays: [3])
        settings.add(first)
        settings.add(second)
        let coordinator = coordinator()
        let challenge = await startRing(coordinator, [first.id, second.id])
        for _ in 0..<4 { await answer(challenge, right: true) }
        let before = await scheduler.calls.filter { $0.hasPrefix("followUp ") }.count
        await scheduler.setSlowFollowUp(true)
        await scheduler.setSlowStop(true)
        async let earlier: Void = coordinator.attend()
        await Task.yield()
        await answer(challenge, right: true)
        _ = await earlier
        #expect(await scheduler.rings.isEmpty, "a follow-up was queued after the challenge was met")
        // whichever alarm silence() visited first was in flight; the other must never be requested (rings order varies)
        #expect(await scheduler.calls.filter { $0.hasPrefix("followUp ") }.count - before <= 1, "the second alarm's follow-up was requested after the challenge was met")
    }

    @Test func aLeaveMidwayThroughTwoAlarmsLeavesNoFollowUpAfterTheChallengeIsMet() async throws {
        let first = Alarm(hour: 7, minute: 0, repeatDays: [2]), second = Alarm(hour: 7, minute: 0, repeatDays: [3])
        settings.add(first)
        settings.add(second)
        let coordinator = coordinator()
        let challenge = await startRing(coordinator, [first.id, second.id])
        for _ in 0..<4 { await answer(challenge, right: true) }
        let before = await scheduler.calls.filter { $0.hasPrefix("followUp ") }.count
        await scheduler.setSlowFollowUp(true)
        await scheduler.setSlowStop(true)
        async let earlier: Void = coordinator.leave()
        await Task.yield()
        await answer(challenge, right: true)
        _ = await earlier
        #expect(await scheduler.rings.isEmpty, "a follow-up was queued after the challenge was met")
        #expect(await scheduler.calls.filter { $0.hasPrefix("followUp ") }.count - before <= 1, "the second alarm's follow-up was requested after the challenge was met")
    }

    @Test func aSnoozeMidwayWhileTheChallengeIsMetAddsNoSnoozeToTheNextRing() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()
        let challenge = await startRing(coordinator, [alarm.id])
        for _ in 0..<4 { await answer(challenge, right: true) }
        await scheduler.setSlowFollowUp(true)
        async let earlier: Void = coordinator.snooze()
        await Task.yield()
        await answer(challenge, right: true)
        _ = await earlier
        #expect(settings.cardsNeeded == nil, "a snooze started before the challenge was met raised the next ring's cards")
        clock.now += 7 * 24 * 3600   // the next ring is a week later
        #expect(await startRing(coordinator, [alarm.id]).needed == ChallengeProgress.baseCount)
    }

    @Test func aStopMidwayWhileTheChallengeIsMetLeavesNothingPendingAndTheNextRingAtTheBaseCount() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()
        let challenge = await startRing(coordinator, [alarm.id])
        for _ in 0..<4 { await answer(challenge, right: true) }
        await scheduler.setSlowFollowUp(true)
        async let earlier: Void = coordinator.stopped(alarmID: alarm.id)
        await Task.yield()
        await answer(challenge, right: true)
        _ = await earlier
        #expect(settings.pendingAlarmIDs.isEmpty && settings.lockReason(for: alarm.id) == nil, "a Stop begun before the challenge was met locked the alarm again")
        #expect(await scheduler.rings.isEmpty)
        #expect(settings.cardsNeeded == nil)
        clock.now += 7 * 24 * 3600   // the next ring is a week later
        #expect(await startRing(coordinator, [alarm.id]).needed == ChallengeProgress.baseCount)
    }

    @Test func anAttendOrLeaveArrivingWhileTheChallengeIsBeingMetSchedulesNothing() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()
        let challenge = await startRing(coordinator, [alarm.id])
        for _ in 0..<4 { await answer(challenge, right: true) }
        await scheduler.setSlowFollowUp(true)
        async let meeting: Void = answer(challenge, right: true)
        await Task.yield()
        await coordinator.attend()
        await coordinator.leave()
        _ = await meeting
        #expect(await scheduler.rings.isEmpty)
    }

    @Test func wrongAnswersAreRecordedAndDoNotCancelTheFollowUp() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()
        let challenge = await startRing(coordinator, [alarm.id])
        await challenge.dontKnow()
        #expect(history.rings.first?.cardsAnswered == 1 && history.rings.first?.cardsRight == 0)
        #expect(await scheduler.rings[alarm.id] != nil)
    }

    @Test func twoAlarmsRingingAtOnceShareOneChallengeThatStopsBoth() async throws {
        let a = Alarm(hour: 7, minute: 0, repeatDays: [2]), b = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(a)
        settings.add(b)
        let coordinator = coordinator()
        let challenge = await startRing(coordinator, [a.id])
        await coordinator.ring([b.id])
        #expect(coordinator.challenge === challenge)
        for _ in 0..<5 { await answer(challenge, right: true) }
        #expect(await scheduler.rings.isEmpty)
        #expect(settings.lockReason(for: a.id) == nil && settings.lockReason(for: b.id) == nil)
        #expect(history.rings.count == 2 && history.rings.allSatisfy { $0.stoppedAt != nil })
    }

    @Test func aOneTimeAlarmIsCancelledAndTurnedOffOnceMet() async throws {
        let alarm = Alarm(hour: 7, minute: 0)
        settings.add(alarm)
        let coordinator = coordinator()
        let challenge = await startRing(coordinator, [alarm.id])
        for _ in 0..<5 { await answer(challenge, right: true) }
        #expect(settings.alarms.first?.isOn == false)
        #expect(await scheduler.calls.contains("cancel \(alarm.id)"))
    }

    @Test func aRefusedPermissionSchedulesNothingAndReportsIt() async throws {
        settings.add(Alarm(hour: 7, minute: 0))
        await scheduler.setAllowed(false)
        let coordinator = coordinator()
        await coordinator.scheduleAll()
        #expect(coordinator.permissionRefused)
        #expect(await scheduler.calls.isEmpty)
    }

    @Test func scheduleAllSchedulesAlarmsThatAreOnAndCancelsTheOthers() async throws {
        let on = Alarm(hour: 7, minute: 0), off = Alarm(hour: 8, minute: 0, isOn: false)
        settings.add(on)
        settings.add(off)
        let coordinator = coordinator()
        await coordinator.scheduleAll()
        #expect(!coordinator.permissionRefused)
        #expect(await scheduler.calls == ["schedule \(on.id)", "cancel \(off.id)"])
    }

    // MARK: A follow-up after the app was killed

    @Test func aFollowUpAfterTheAppWasKilledResumesTheSameChallengeAndRecord() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let first = coordinator()
        let challenge = await startRing(first, [alarm.id])
        await answer(challenge, right: true)
        await answer(challenge, right: true)
        await first.snooze()
        let recordID = try #require(history.rings.first?.id)

        let second = coordinator()   // the process was killed: nothing is left in memory
        let resumed = await startRing(second, [alarm.id])
        #expect(resumed.needed == 8, "5 - 2 right + 5 for the snooze")
        #expect(history.rings.count == 1 && history.rings.first?.id == recordID)
        for _ in 0..<8 { await answer(resumed, right: true) }
        let ring = try #require(history.rings.first)
        #expect(ring.stoppedAt != nil && ring.cardsAnswered == 10 && ring.snoozes == 1)
        #expect(settings.lockReason(for: alarm.id) == nil)
    }

    @Test func anotherAlarmRingingAfterTheAppWasKilledJoinsTheAlarmStillPendingInOneChallenge() async throws {
        let a = Alarm(hour: 7, minute: 0, repeatDays: [2]), b = Alarm(hour: 7, minute: 5, repeatDays: [2])
        settings.add(a)
        settings.add(b)
        let first = coordinator()
        let challenge = await startRing(first, [a.id])
        await answer(challenge, right: true)
        await first.snooze()   // 5 - 1 = 4 cards still needed

        let second = coordinator()   // killed; A is still pending when B rings
        let joined = await startRing(second, [b.id])
        #expect(joined.needed == 4)
        #expect(settings.cardsNeeded == 4 && settings.pendingAlarmIDs == [a.id, b.id])
        for _ in 0..<4 { await answer(joined, right: true) }
        #expect(settings.lockReason(for: a.id) == nil && settings.lockReason(for: b.id) == nil)
        #expect(settings.cardsNeeded == nil && second.challenge == nil)
        #expect(history.rings.count == 2 && history.rings.allSatisfy { $0.stoppedAt != nil })
        #expect(await scheduler.rings.isEmpty)
    }

    @Test func aSnoozeAfterTheAppWasKilledStillAddsToTheSameRecord() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        _ = await startRing(coordinator(), [alarm.id])
        let second = coordinator()
        _ = await startRing(second, [alarm.id])
        await second.snooze()
        #expect(history.rings.count == 1 && history.rings.first?.snoozes == 1)
    }

    @Test func stoppingARingTheAppNeverHeardOfLocksTheAlarmOpensItsRecordAndRingsAgain() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        await coordinator().stopped(alarmID: alarm.id)
        #expect(await scheduler.rings[alarm.id] == clock.now.addingTimeInterval(9 * 60))
        #expect(settings.lockReason(for: alarm.id) != nil)
        #expect(history.rings.map(\.alarmID) == [alarm.id] && history.rings.first?.stoppedAt == nil)

        let later = coordinator()   // the follow-up rings and the app opens
        let challenge = await startRing(later, [alarm.id])
        #expect(history.rings.count == 1, "one record per ringing episode")
        #expect(challenge.needed == 10, "the Stop added 5 cards")
        for _ in 0..<10 { await answer(challenge, right: true) }
        #expect(history.rings.first?.stoppedAt != nil && settings.lockReason(for: alarm.id) == nil)
    }

    @Test func aLateStopAfterTheRingWasMetDoesNotRingAgainButTheNextDaysUnheardRingDoes() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [1, 2, 3, 4, 5, 6, 7])
        settings.add(alarm)
        clock.now = try #require(alarm.nextRing(clock: clock))
        let coordinator = coordinator()
        let challenge = await startRing(coordinator, [alarm.id])
        clock.now += 120
        for _ in 0..<5 { await answer(challenge, right: true) }
        #expect(history.rings.first?.stoppedAt != nil)

        clock.now += 5
        let chain = await scheduler.reRings[alarm.id]
        await coordinator.stopped(alarmID: alarm.id)   // the Stop intent arrives late
        #expect(await scheduler.reRings[alarm.id] == chain && settings.lockReason(for: alarm.id) == nil, "nothing moved")
        #expect(history.rings.count == 1)

        clock.now = try #require(alarm.nextRing(clock: clock)) + 3   // tomorrow's ring, never heard, stopped
        await coordinator.stopped(alarmID: alarm.id)
        #expect(await scheduler.rings[alarm.id] != nil && settings.lockReason(for: alarm.id) != nil)
        #expect(history.rings.count == 2)
    }

    @Test func stoppingAnAlarmThatIsOffOrGoneDoesNotRingAgain() async throws {
        let off = Alarm(hour: 7, minute: 0, isOn: false)
        settings.add(off)
        let coordinator = coordinator()
        await coordinator.stopped(alarmID: off.id)
        await coordinator.stopped(alarmID: UUID())
        #expect(await scheduler.rings.isEmpty && history.rings.isEmpty)
        #expect(settings.lockReason(for: off.id) == nil)
    }

    @Test func twoConcurrentScheduleAllsLeaveEveryAlarmThatIsOnScheduled() async throws {
        let alarms = [Alarm(hour: 7, minute: 0, repeatDays: [2]), Alarm(hour: 8, minute: 0), Alarm(hour: 9, minute: 0, repeatDays: [1, 7])]
        alarms.forEach { settings.add($0) }
        await scheduler.setRefusesOverlappingSchedule(true)
        let coordinator = coordinator()
        async let a: Void = coordinator.scheduleAll()
        async let b: Void = coordinator.scheduleAll()
        _ = await (a, b)
        #expect(await scheduler.scheduled == Set(alarms.map(\.id)) && coordinator.failedIDs.isEmpty)
    }

    @Test func scheduleAllLeavesAnUnchangedAlarmAloneAndSchedulesAChangedOne() async throws {
        var alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()
        await coordinator.scheduleAll()
        await coordinator.scheduleAll()
        #expect(await scheduler.calls == ["schedule \(alarm.id)"], "the second pass neither cancels nor schedules it")
        alarm.label = "Gym"
        try settings.update(alarm)
        await coordinator.scheduleAll()
        #expect(await scheduler.calls == ["schedule \(alarm.id)", "schedule \(alarm.id)"])
    }

    @Test func aRefusedScheduleIsTriedAgainAndNotLost() async throws {
        var alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        await scheduler.setRefuseSchedules(1)
        let coordinator = coordinator()
        await coordinator.scheduleAll()
        #expect(await scheduler.scheduled == [alarm.id] && coordinator.failedIDs.isEmpty)
        alarm.label = "Gym"   // changed, so it is scheduled again
        try settings.update(alarm)
        await scheduler.setRefuseSchedules(2)
        await coordinator.scheduleAll()
        #expect(coordinator.failedIDs == [alarm.id], "refused twice: the list says it may not ring")
    }

    @Test func aRepeatingAlarmStaysOnAndRegisteredAfterItsChallengeIsMet() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [1, 2, 3, 4, 5, 6, 7])
        settings.add(alarm)
        let coordinator = coordinator()
        await coordinator.scheduleAll()
        clock.now = try #require(alarm.nextRing(clock: clock))
        let challenge = await startRing(coordinator, [alarm.id])
        for _ in 0..<5 { await answer(challenge, right: true) }
        #expect(settings.alarms.first?.isOn == true && settings.lockReason(for: alarm.id) == nil)
        let calls = await scheduler.calls
        #expect(!calls.contains("cancel \(alarm.id)"), "met() cancels only the follow-up")
        #expect(await scheduler.scheduled == [alarm.id] && alarm.nextRing(clock: clock) != nil)
    }

    @Test func rescheduleAllLeavesAPendingAlarmAlone() async throws {
        let (ringing, other) = (Alarm(hour: 7, minute: 0, repeatDays: [2]), Alarm(hour: 8, minute: 0, repeatDays: [2]))
        settings.add(ringing)
        settings.add(other)
        let coordinator = coordinator()
        await coordinator.ring([ringing.id])
        await coordinator.scheduleAll()
        let calls = await scheduler.calls
        #expect(!calls.contains("schedule \(ringing.id)") && !calls.contains("cancel \(ringing.id)"))
        #expect(calls.contains("schedule \(other.id)"))
    }

    @Test func aRefusedScheduleIsMarkedAndReported() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()
        await scheduler.setRefuses(true)
        await coordinator.scheduleAll()
        #expect(coordinator.failedIDs == [alarm.id])
        let entries = try await errorLog.recorded()
        #expect(entries.map(\.stage) == ["alarmSchedule"])
        #expect(entries.map(\.languagePairID) == ["zh-Hans>en"] && entries.map(\.appVersion) == ["1.2"])
        #expect(entries.first?.message.isEmpty == false)
        await scheduler.setRefuses(false)
        await coordinator.scheduleAll()
        #expect(coordinator.failedIDs.isEmpty)
    }

    @Test func aRefusedFollowUpIsRetriedReportedAndKeepsASnoozedAlarmRinging() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()
        let challenge = await startRing(coordinator, [alarm.id])
        let needed = challenge.needed
        await scheduler.setRefuses(true)
        await coordinator.snooze()
        #expect(try await errorLog.recorded().map(\.stage) == ["alarmFollowUpSnooze", "alarmFollowUpSnooze"])
        #expect(coordinator.failedIDs == [alarm.id])
        #expect(!(await scheduler.calls.contains("stop \(alarm.id)")))
        #expect(challenge.needed == needed)
    }

    @Test func tryingAgainRetriesARefusedFollowUpOfAPendingAlarm() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [2])
        settings.add(alarm)
        let coordinator = coordinator()
        await scheduler.setRefuses(true)
        await coordinator.ring([alarm.id])
        #expect(coordinator.failedIDs == [alarm.id])
        await scheduler.setRefuses(false)
        await coordinator.scheduleAll()
        #expect(coordinator.failedIDs.isEmpty)
        #expect(await scheduler.rings[alarm.id] == clock.now.addingTimeInterval(AlarmCoordinator.followUpDelay))
        #expect(!(await scheduler.calls.contains("schedule \(alarm.id)")), "the ringing alarm itself is left alone")
    }

    @Test func aRingThatSoundsAgainAddsFiveCardsAndStopOrSnoozeKeepEveryRingHeld() async throws {
        let alarm = Alarm(hour: 7, minute: 0)
        settings.add(alarm)
        let coordinator = coordinator()
        let challenge = await startRing(coordinator, [alarm.id])
        await coordinator.stopped(alarmID: alarm.id)
        #expect(challenge.needed == 5)
        #expect(await scheduler.reRings[alarm.id]?.count == 7)
        #expect(await scheduler.reRings[alarm.id]?.first == clock.now.addingTimeInterval(AlarmCoordinator.snoozeDelay))
        await coordinator.ring([alarm.id])   // the held ring sounds
        #expect(challenge.needed == 10 && challenge.added == 5)
        await coordinator.snooze()
        #expect(challenge.needed == 10)
        #expect(await scheduler.reRings[alarm.id]?.count == 7)
        for _ in 0..<10 { await answer(challenge, right: true) }
        #expect(await scheduler.reRings[alarm.id] == nil)
    }

    @Test func heldRingsThatSoundedUnseenAfterAStopEachAddFiveCardsOnceWhicheverEntryPointSeesThemFirst() async throws {
        let alarm = Alarm(hour: 7, minute: 0)
        settings.add(alarm)
        _ = await startRing(coordinator(), [alarm.id])
        await coordinator().stopped(alarmID: alarm.id)   // Stop; the app is killed
        clock.now += AlarmCoordinator.snoozeDelay + AlarmCoordinator.reRingStep + 5   // two held rings sound unseen
        await coordinator().stopped(alarmID: alarm.id)   // Stop again, unseen
        clock.now += AlarmCoordinator.snoozeDelay + 5    // one more sounds unseen
        let resumed = coordinator()
        resumed.resume()
        #expect(resumed.challenge?.needed == 20, "3 held rings after the first: 5 + 15 cards")
        await resumed.ring([alarm.id])   // the same held ring reported again counts nothing twice
        #expect(resumed.challenge?.needed == 25, "only the ring sounding now is new")
    }

    @Test func aRingOfAMetChallengeStartsNothing() async throws {
        let alarm = Alarm(hour: 7, minute: 0, repeatDays: [1, 2, 3, 4, 5, 6, 7])
        settings.add(alarm)
        clock.now = try #require(alarm.nextRing(clock: clock))
        let coordinator = coordinator()
        let challenge = await startRing(coordinator, [alarm.id])
        clock.now += 120
        for _ in 0..<5 { await answer(challenge, right: true) }
        clock.now += 3600 * 10   // another alarm's Stop reports it ringing in the evening
        await coordinator.ring([alarm.id])
        #expect(coordinator.challenge == nil && settings.pendingAlarmIDs.isEmpty && history.rings.count == 1)
    }

    @Test func theLogDatesEveryRingSetMovedAndCleared() async throws {
        let alarm = Alarm(hour: 7, minute: 0)
        settings.add(alarm)
        let lines = Stages()
        let (store, clock, dictionary) = (store, clock, dictionary)
        let coordinator = AlarmCoordinator(settings: settings, history: history, scheduler: scheduler, clock: clock,
                                           errors: errorLog.reporter, log: { lines.add($0) }) {
            AlarmChallenge(store: store, language: SimplifiedChinese(dictionary: dictionary), errors: .test, clock: clock, shuffle: { $0.sorted() })
        }
        await coordinator.scheduleAll()
        let challenge = await startRing(coordinator, [alarm.id])
        for _ in 0..<5 { await answer(challenge, right: true) }
        let all = lines.all
        #expect(all.contains { $0.hasPrefix("rings set ") && $0.contains("first=20") }, "dated")
        #expect(all.contains { $0.hasPrefix("rings moved ") && $0.contains(" from=20") })
        #expect(all.contains { $0.hasPrefix("rings cleared ") })
    }

}

final class Stages: @unchecked Sendable {
    private let lock = NSLock()
    private var stages: [String] = []
    func add(_ stage: String) { lock.withLock { stages.append(stage) } }
    var all: [String] { lock.withLock { stages } }
}
