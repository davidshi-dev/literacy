import LiteracyKit

extension AppServices {
    static var resolvedGateAuthorization: any GateAuthorizing {
        #if DEBUG
        UITestProfile.gateAuthorization ?? SystemGateAuthorization()
        #else
        SystemGateAuthorization()
        #endif
    }

    static var resolvedGateBlocker: any GateBlocking {
        #if DEBUG
        UITestProfile.gateBlocker ?? SystemGateBlocker()
        #else
        SystemGateBlocker()
        #endif
    }

    /// Story 3: gates passed and cards answered today and this week, read off the main actor. Nil while no app is gated
    /// or nothing was answered yet this week, so practice shows nothing.
    func gateTallies() async -> (today: GateTally, week: GateTally)? {
        let blocker = gateBlocker
        return await Task.detached {
            guard !blocker.apps.isEmpty else { return nil }
            let stats = GateStats(defaults: AppGroup.defaults)
            let week = stats.thisWeek
            return week.answered > 0 ? (stats.today, week) : nil
        }.value
    }

    /// Keeps the app gate's cards ready (016-app-gate-practice): the answers given on a blocking screen become practice,
    /// then the deck is refilled when it runs low, and an app whose last pass could not lift the block is opened.
    /// Store work runs off the main actor. Does nothing while no app is gated.
    /// A call while one is running asks it for one more pass (the apps may have changed) and returns.
    func refreshGate() async {
        if gateRefreshing { gateRefreshAgain = true; return }
        gateRefreshing = true
        defer { gateRefreshing = false }
        repeat {
            gateRefreshAgain = false
            await refreshGateOnce()
        } while gateRefreshAgain
    }

    private func refreshGateOnce() async {
        let blocker = gateBlocker
        let apps = blocker.apps
        guard !apps.isEmpty else { return }
        let keys = apps.map(\.key)
        let gate = Gate(defaults: AppGroup.defaults)
        let store = store, errors = errorReporter
        await Task.detached {
            for key in keys { gate.retryUnlock(for: key, errors: errors) { try blocker.lift(key, minutes: $0) } }
        }.value
        await Task.detached { await gate.recordPractice(in: store, errors: errors, startLevel: StartLevel(defaults: AppGroup.defaults)) }.value
        guard gate.needsCards(for: keys) else { return }
        #if DEBUG
        if UITestProfile.gateBlocker != nil { return }   // a gate flow's deck is the fixed one (UITestProfile.resetGate)
        #endif
        let language = languages.language, native = languages.native.minimalIdentifier
        let key = WordSchedule.key(language: language.id, native: native)
        let monthSet = await Task.detached { WordScheduleFile.shared.read().pairs[key]?.set ?? [] }.value
        let preparer = GatePreparer(store: store, language: language, native: native, monthSet: monthSet, errors: errors,
                                    startLevel: StartLevel(defaults: AppGroup.defaults))
        let toLearn = await preparer.toLearnWords()
        gate.refill(with: await preparer.cards(count: gate.cardsWanted(for: keys)), toLearn: toLearn)
    }
}
