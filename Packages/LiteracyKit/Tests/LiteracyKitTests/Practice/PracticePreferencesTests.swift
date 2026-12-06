import Foundation
import Testing
@testable import LiteracyKit

struct PracticePreferencesTests {
    func make() -> (PracticePreferences, String) {
        let suite = "PracticePreferencesTests.\(UUID().uuidString)"
        return (PracticePreferences(defaults: UserDefaults(suiteName: suite)!), suite)
    }

    /// An install that chose its card kinds before the sentence kinds existed.
    func installWithOldKinds(_ kinds: [String]) -> (PracticePreferences, UserDefaults) {
        let defaults = UserDefaults(suiteName: "PracticePreferencesTests.\(UUID().uuidString)")!
        defaults.set(kinds, forKey: "practice.kinds")
        return (PracticePreferences(defaults: defaults), defaults)
    }

    @Test func anInstallThatChoseTheThreeOldKindsGetsAllSevenAndLosesTheOldKey() {
        let (preferences, defaults) = installWithOldKinds(["read", "writeReading", "chooseMeaning"])
        #expect(preferences.kinds == Set(CardKind.allCases))
        #expect(defaults.object(forKey: "practice.kinds") == nil)
        #expect(preferences.kinds == Set(CardKind.allCases), "and reads the same again")
    }

    @Test func aKindSwitchedOffBeforeStaysOff() {
        let (preferences, defaults) = installWithOldKinds(["read", "chooseMeaning"])
        #expect(preferences.kinds == Set(CardKind.allCases).subtracting([.writeReading]))
        #expect(defaults.object(forKey: "practice.kinds") == nil)
        #expect(preferences.kinds.count == 6)
    }

    @Test func aChoiceMadeAfterTheConversionIsKept() {
        let (preferences, defaults) = installWithOldKinds(["read", "writeReading"])
        preferences.kinds = [.read, .fillGap]
        #expect(PracticePreferences(defaults: defaults).kinds == [.read, .fillGap])
        #expect(defaults.object(forKey: "practice.kinds") == nil)
    }

    @Test func theLastKindCannotBeSwitchedOff() {
        let (preferences, _) = make()
        preferences.kinds = [.read]
        preferences.kinds = []
        #expect(preferences.kinds == [.read])
    }

    @Test func defaultsAreAllKindsTwentyCardsAndTenNewWords() {
        let (preferences, _) = make()
        #expect(preferences.kinds == Set(CardKind.allCases) && preferences.kinds.count == 7)
        #expect(preferences.sessionLength == 20)
        #expect(preferences.newPerDay == 10)
    }

    @Test func choicesAreKept() {
        let (preferences, suite) = make()
        preferences.kinds = [.read, .chooseMeaning]
        preferences.sessionLength = 30
        preferences.newPerDay = 5
        let again = PracticePreferences(defaults: UserDefaults(suiteName: suite)!)
        #expect(again.kinds == [.read, .chooseMeaning])
        #expect(again.sessionLength == 30)
        #expect(again.newPerDay == 5)
    }

    @Test func atLeastOneKindStaysOn() {
        let (preferences, _) = make()
        preferences.kinds = []
        #expect(preferences.kinds == Set(CardKind.allCases))
        preferences.kinds = [.writeReading]
        preferences.kinds = []
        #expect(preferences.kinds == [.writeReading])
    }

    @Test func onlyTheOfferedCountsAreAccepted() {
        let (preferences, _) = make()
        preferences.sessionLength = 7
        preferences.newPerDay = 99
        #expect(preferences.sessionLength == 20)
        #expect(preferences.newPerDay == 10)
        preferences.sessionLength = 10
        preferences.newPerDay = 20
        #expect(preferences.sessionLength == 10 && preferences.newPerDay == 20)
    }
}
