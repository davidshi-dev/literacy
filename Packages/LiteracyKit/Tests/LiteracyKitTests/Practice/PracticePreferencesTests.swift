import Foundation
import Testing
@testable import LiteracyKit

struct PracticePreferencesTests {
    func make() -> (PracticePreferences, String) {
        let suite = "PracticePreferencesTests.\(UUID().uuidString)"
        return (PracticePreferences(defaults: UserDefaults(suiteName: suite)!), suite)
    }

    @Test func defaultsAreAllKindsTwentyCardsAndTenNewWords() {
        let (preferences, _) = make()
        #expect(preferences.kinds == Set(CardKind.allCases))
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
