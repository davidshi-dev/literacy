import Foundation
import LiteracyKit
import Observation

/// The app's alarm wiring (012-alarm-practice): the settings, the coordinator over the system's alarm service (or
/// the UI tests' stand-in) and the route to the challenge: the cards show whenever a challenge is unmet and the app
/// is opened or an alarm rings, however it was opened. The logic is in the kit's `AlarmCoordinator`.
@MainActor @Observable
final class AlarmServices {
    static let shared = AlarmServices(services: .shared)

    let settings = AlarmSettings(defaults: AppGroup.defaults)
    let coordinator: AlarmCoordinator
    /// The challenge is on screen.
    var isAnswering = false
    /// Notifications are not allowed: the backup and warning notifications can't show.
    private(set) var notificationsOff = false
    @ObservationIgnored private let notifier: any AlarmNotifying
    @ObservationIgnored private let scheduler: any AlarmScheduling
    /// Tells when system alarms start ringing; nil for the stand-in, which rings through `ring`.
    @ObservationIgnored private let started: AsyncStream<[UUID]>?

    init(services: AppServices) {
        let scheduler: any AlarmScheduling
        var started: AsyncStream<[UUID]>?
        #if DEBUG
        if let fake = UITestProfile.alarmScheduler { scheduler = fake } else { (scheduler, started) = Self.system }
        #else
        (scheduler, started) = Self.system
        #endif
        self.started = started
        self.scheduler = scheduler
        #if DEBUG
        notifier = UITestProfile.alarmNotifier ?? UserNotificationAlarmNotifier()
        #else
        notifier = UserNotificationAlarmNotifier()
        #endif
        coordinator = AlarmCoordinator(settings: settings, history: AlarmHistory(defaults: AppGroup.defaults), scheduler: scheduler,
                                       errors: services.errorReporter, notifier: notifier, log: Self.log) {
            AlarmChallenge(store: services.store, language: services.languages.language,
                           errors: services.errorReporter,
                           native: services.languages.native.minimalIdentifier,
                           gate: Gate(defaults: AppGroup.defaults), hidden: HiddenSentences(defaults: AppGroup.defaults),
                           startLevel: StartLevel(defaults: AppGroup.defaults), events: services.events)
        }
    }

    /// One timed line in the app group's diagnostics log (`tools/device_probe.sh` pulls it).
    nonisolated static func log(_ line: String) { DiagnosticsLog.app.write("alarm \(line)") }

    private static var system: (any AlarmScheduling, AsyncStream<[UUID]>?) {
        let scheduler = SystemAlarmScheduler()
        return (scheduler, scheduler.started)
    }

    /// Puts alarms back with the system after a restart, and follows the system alarms ringing while the app runs
    /// (the backstop to the Stop intent). Runs for the life of the app.
    func start() async {
        Self.log("start build=\(AppVersion.current)")
        #if DEBUG
        let launched = UITestProfile.ringAtLaunch(settings)
        if let fake = scheduler as? FakeAlarmScheduler { await fake.whenRinging { [weak self] id in await self?.ring([id]) } }
        #endif
        // The cards load while the alarms are put back and the listener starts: neither waits for the first card.
        Task { await show() }
        if !settings.alarms.isEmpty {
            await coordinator.scheduleAll()
            _ = await coordinator.check()
            notificationsOff = !(await notifier.permissionGranted())
        }
        #if DEBUG
        if let (id, how) = launched {
            switch how {
            case .answer: answer(id)
            case .stop: await stopped(id); await show() // the tap on the alert then opens the cards
            case .pending, .missed: break   // `show` finds it, as it finds a challenge left by a killed app
            }
        }
        #endif
        guard let started else { return }
        for line in SystemAlarmScheduler().dump() { Self.log(line) }
        for await ids in started {
            let known = Set(settings.alarms.map(\.id))
            let ringing = ids.filter(known.contains)
            if !ringing.isEmpty { await ring(ringing) }
        }
    }

    /// The first saved alarm asks for notification permission (nothing happens once it has been asked).
    func askForNotifications() async {
        notificationsOff = !(await notifier.requestPermission())
    }

    /// Rings the alarm in 10 seconds through its challenge, to check that it works.
    func testRing(_ id: UUID) async { await coordinator.testRing(alarmID: id) }

    /// The alarms rang: lock them, begin their one challenge and show it. The alarm falls silent when its first card
    /// shows (`AlarmChallengeView`).
    func ring(_ ids: [UUID]) async {
        isAnswering = true
        await coordinator.ring(ids) { Task { await self.coordinator.challenge?.start() } }
        await coordinator.challenge?.start()
    }

    /// The app opened (launch, the alert tapped, or the scene became active): a challenge left unmet shows its cards, the
    /// alarm's own follow-up already set. Nothing happens when no challenge is pending.
    func show() async {
        guard !settings.pendingAlarmIDs.isEmpty else { return }
        isAnswering = true
        coordinator.resume()
        await coordinator.challenge?.start()
    }

    /// "Answer" was pressed on a ringing alarm: the challenge screen opens at once and fills in when the ring is
    /// handled, resuming a pending challenge after the app was killed. The alarm falls silent at once, and the minute
    /// before it rings again restarts when the first card shows.
    func answer(_ id: UUID?) {
        Self.log("answer intent run")
        isAnswering = true
        Task {
            await ring(id.map { [$0] } ?? [])
            await coordinator.attend()
        }
    }

    /// The system's Stop was pressed: a snooze. The app stays closed; tapping the alert opens it and `show` finds the cards.
    func stopped(_ id: UUID?) async {
        Self.log("stop intent run")
        if let id { await coordinator.stopped(alarmID: id) }
    }

    /// The challenge screen closed: an unmet challenge rings again a minute later.
    func close() {
        isAnswering = false
        Task { await coordinator.leave() }
    }
}
