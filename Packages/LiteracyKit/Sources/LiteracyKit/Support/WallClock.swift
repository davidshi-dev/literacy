import Foundation

/// The current time and calendar, handed to whatever needs "now" or "today" so a test can set them.
public protocol WallClock: Sendable {
    var now: Date { get }
    var calendar: Calendar { get }
}

public struct SystemWallClock: WallClock {
    public init() {}
    public var now: Date { .now }
    public var calendar: Calendar { .current }
}
