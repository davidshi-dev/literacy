import Foundation
@testable import LiteracyKit

/// A settable time for sessions and the scheduler; the calendar is fixed to UTC so day boundaries are exact.
final class FakeWallClock: WallClock, @unchecked Sendable {
    var now: Date
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    init(_ now: Date = Date(timeIntervalSince1970: 1_700_000_000)) { self.now = now }

    func advance(days: Double) { now = now.addingTimeInterval(days * 86_400) }
}
