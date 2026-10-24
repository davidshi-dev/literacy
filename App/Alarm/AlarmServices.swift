import Foundation
import LiteracyKit
import Observation

/// The app's alarm wiring (012-alarm-practice): the settings, the coordinator over the system's alarm service (or
/// the UI tests' stand-in) and the route to the challenge. The logic is in the kit's `AlarmCoordinator`.
@MainActor @Observable
final class AlarmServices {
    static let shared = AlarmServices(services: .shared)

    let settings = AlarmSettings(defaults: AppGroup.defaults)
    let coordinator: AlarmCoordinator
    /// The challenge is on screen (opened by the alert's "Answer" button).
    var isAnswering = false
    /// Tells when system alarms start ringing; nil for the stand-in, which rings through `ring`.
    @ObservationIgnored private let started: AsyncStream<[UUID]>?

    init(services: AppServices) {
        #if DEBUG
        UITestProfile.resetAlarms(AppGroup.defaults)
        #endif
        let scheduler: any AlarmScheduling
        var started: AsyncStream<[UUID]>?
        #if DEBUG
        if let fake = UITestProfile.alarmScheduler { scheduler = fake } else { (scheduler, started) = Self.system }
        #else
        (scheduler, started) = Self.system
        #endif
        self.started = started
        let pairID = services.languages.pairID
        coordinator = AlarmCoordinator(settings: settings, history: AlarmHistory(defaults: AppGroup.defaults), scheduler: scheduler,
                                       report: { stage, error in
            TelemetryWriter.app.record(TelemetryErrorEntry(stage: stage, error: error, languagePairID: pairID, appVersion: AppVersion.current))
        }) {
            AlarmChallenge(store: services.store, language: services.languages.language,
                           native: services.languages.native.minimalIdentifier)
        }
    }

    private static var system: (any AlarmScheduling, AsyncStream<[UUID]>?) {
        let scheduler = SystemAlarmScheduler()
        return (scheduler, scheduler.started)
    }

    /// Puts alarms back with the system after a restart, and follows the system alarms ringing while the app runs
    /// (the backstop to the Stop intent). Runs for the life of the app.
    func start() async {
        if !settings.alarms.isEmpty { await coordinator.scheduleAll() }
        #if DEBUG
        if let id = UITestProfile.ringAtLaunch(settings) { answer(id) }
        #endif
        guard let started else { return }
        for await ids in started {
            let known = Set(settings.alarms.map(\.id))
            let ringing = ids.filter(known.contains)
            if !ringing.isEmpty { await ring(ringing) }
        }
    }

    /// The alarms rang: lock them and begin their one challenge.
    func ring(_ ids: [UUID]) async {
        let had = coordinator.challenge != nil
        await coordinator.ring(ids)
        if !had { await coordinator.challenge?.start() }
    }

    /// "Answer" was pressed on a ringing alarm: the challenge screen opens at once and fills in when the ring is
    /// handled, resuming a pending challenge after the app was killed. The alarm falls silent while it is answered.
    func answer(_ id: UUID?) {
        isAnswering = true
        Task {
            await ring(id.map { [$0] } ?? [])
            await coordinator.attend()
        }
    }

    /// The challenge screen closed: an unmet challenge rings again a minute later.
    func close() {
        isAnswering = false
        Task { await coordinator.leave() }
    }
}
