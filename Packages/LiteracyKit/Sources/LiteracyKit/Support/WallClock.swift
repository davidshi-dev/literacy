import Foundation

/// The current time and calendar. Callers get them from here, so a test can set "now" or "today".
public protocol WallClock: Sendable {
    var now: Date { get }
    var calendar: Calendar { get }
}

public struct SystemWallClock: WallClock {
    public init() {}
    public var now: Date { .now }
    public var calendar: Calendar { .current }
}
