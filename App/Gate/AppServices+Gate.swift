import LiteracyKit

extension AppServices {
    /// Keeps the app gate's cards ready (016-app-gate-practice): the answers given on a blocking screen become practice,
    /// then the deck is refilled when it runs low. Store work runs off the main actor. Does nothing while no app is gated.
    func refreshGate() async {
        guard !SystemGateBlocker().apps.isEmpty else { return }
        let gate = Gate(defaults: AppGroup.defaults)
        let store = store, errors = errorReporter
        await Task.detached { await gate.recordPractice(in: store, errors: errors) }.value
        guard gate.needsCards else { return }
        let language = languages.language, native = languages.native.minimalIdentifier
        let key = WordSchedule.key(language: language.id, native: native)
        let monthSet = await Task.detached { WordScheduleFile.shared.read().pairs[key]?.set ?? [] }.value
        let preparer = GatePreparer(store: store, language: language, native: native, monthSet: monthSet, errors: errors)
        gate.refill(with: await preparer.cards())
    }
}
