import Testing
@testable import LiteracyKit

/// 001-screenshot-translate-and-capture FR-047: the engine is warmed once and an "installed" answer is reused, until a
/// translation finds the pack missing.
struct TranslatorReadinessTests {
    @Test func startsNotWarmAndNotKnownInstalled() {
        let readiness = TranslatorReadiness()
        #expect(!readiness.isWarm && !readiness.knownInstalled)
    }

    @Test func remembersWarmthAndAnInstalledAnswer() {
        let readiness = TranslatorReadiness()
        readiness.markWarm()
        readiness.markInstalled()
        #expect(readiness.isWarm && readiness.knownInstalled)
    }

    @Test func aMissingPackForgetsBoth() {
        let readiness = TranslatorReadiness()
        readiness.markWarm()
        readiness.markInstalled()
        readiness.reset()
        #expect(!readiness.isWarm && !readiness.knownInstalled)
    }
}
