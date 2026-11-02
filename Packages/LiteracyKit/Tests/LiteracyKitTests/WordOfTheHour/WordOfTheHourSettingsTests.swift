import Foundation
import Testing
@testable import LiteracyKit

struct WordOfTheHourSettingsTests {
    func settings() -> WordOfTheHourSettings {
        WordOfTheHourSettings(defaults: UserDefaults(suiteName: "wordhour-\(UUID().uuidString)")!)
    }

    @Test func defaultsAreEightAndTwentyTwo() {
        let s = settings()
        #expect(s.firstHour == 8 && s.lastHour == 22)
    }

    @Test func theLastHourNeverGoesBeforeTheFirst() {
        let s = settings()
        s.lastHour = 5
        #expect(s.lastHour == 8, "a last hour before the first is held at the first")
        s.firstHour = 23
        #expect(s.firstHour == 23 && s.lastHour == 23, "moving the first past the stored last carries the last")
        s.firstHour = 6
        s.lastHour = 20
        #expect(s.firstHour == 6 && s.lastHour == 20)
        s.firstHour = 25
        #expect(s.firstHour == 23)
    }

    @Test func wordsPerMonthIsFiftyToThreeHundredInStepsOfFiftyAndDefaultsToOneFifty() {
        let s = settings()
        #expect(s.wordsPerMonth == 150)
        for (set, read) in [(50, 50), (200, 200), (300, 300), (0, 50), (49, 50), (130, 150), (1000, 300), (-5, 50)] {
            s.wordsPerMonth = set
            #expect(s.wordsPerMonth == read, "\(set) reads as \(read)")
        }
    }
}
