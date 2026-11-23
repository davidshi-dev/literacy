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

    /// Gates passed and cards answered today and this week, read off the main actor. Nil if no app is gated
    /// or nothing was answered this week.
    func gateTallies() async -> (today: GateTally, week: GateTally)? {
        let blocker = gateBlocker
        return await Task.detached {
            guard !blocker.apps.isEmpty else { return nil }
            let stats = GateStats(defaults: AppGroup.defaults)
            let week = stats.thisWeek
            return week.answered > 0 ? (stats.today, week) : nil
        }.value
    }

    /// Keeps the app gate's cards ready. It records the answers from a blocking screen as practice,
    /// refills the deck when it runs low, and opens an app whose last pass could not lift the block.
    /// Store work runs off the main actor. Does nothing if no app is gated.
    /// A call during a run asks that run for one more pass, because the apps can change. The call then returns.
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
        if UITestProfile.gateHasFixedDeck { return }   // a gate flow uses the fixed deck (UITestProfile.resetGate)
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
