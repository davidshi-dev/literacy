import LiteracyKit

extension AppServices {
    /// Keeps the app gate's cards ready (016-app-gate-practice): the answers given on a blocking screen become practice,
    /// then the deck is refilled when it runs low, and an app whose last pass could not lift the block is opened.
    /// Store work runs off the main actor. Does nothing while no app is gated.
    func refreshGate(blocker: (any GateBlocking)? = nil) async {
        #if DEBUG
        let blocker = blocker ?? UITestProfile.gateBlocker ?? SystemGateBlocker()
        #else
        let blocker = blocker ?? SystemGateBlocker()
        #endif
        let apps = blocker.apps
        guard !apps.isEmpty else { return }
        let gate = Gate(defaults: AppGroup.defaults)
        let store = store, errors = errorReporter
        await Task.detached {
            for app in apps { gate.retryUnlock(for: app.key, errors: errors) { try blocker.lift(app.key, minutes: $0) } }
        }.value
        await Task.detached { await gate.recordPractice(in: store, errors: errors) }.value
        guard gate.needsCards else { return }
        let language = languages.language, native = languages.native.minimalIdentifier
        let key = WordSchedule.key(language: language.id, native: native)
        let monthSet = await Task.detached { WordScheduleFile.shared.read().pairs[key]?.set ?? [] }.value
        let preparer = GatePreparer(store: store, language: language, native: native, monthSet: monthSet, errors: errors)
        gate.refill(with: await preparer.cards())
    }
}
