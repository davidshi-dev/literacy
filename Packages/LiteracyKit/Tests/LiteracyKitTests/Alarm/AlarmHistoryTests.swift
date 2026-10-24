import Foundation
import Testing
@testable import LiteracyKit

final class AlarmHistoryTests {
    let suite = "AlarmHistoryTests.\(UUID().uuidString)"
    var history: AlarmHistory { AlarmHistory(defaults: UserDefaults(suiteName: suite)!) }

    deinit { removeSuite(suite) }

    @Test func aRingIsRecordedWithItsStopSnoozesAndAnswers() {
        var ring = AlarmHistory.Ring(alarmID: UUID(), rangAt: Date(timeIntervalSince1970: 100))
        history.save(ring)
        #expect(history.rings == [ring])
        ring.snoozes = 2
        ring.cardsAnswered = 9
        ring.cardsRight = 7
        ring.stoppedAt = Date(timeIntervalSince1970: 900)
        history.save(ring)
        #expect(history.rings == [ring], "saving the same ring again replaces it")
    }

    @Test func onlyTheLastHundredAreKept() {
        for i in 0..<130 { history.save(.init(alarmID: UUID(), rangAt: Date(timeIntervalSince1970: Double(i)))) }
        let rings = history.rings
        #expect(rings.count == 100)
        #expect(rings.first?.rangAt == Date(timeIntervalSince1970: 30) && rings.last?.rangAt == Date(timeIntervalSince1970: 129))
    }
}
