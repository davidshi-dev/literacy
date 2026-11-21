import Foundation

/// One record for each ring, newest last, in the shared defaults. It keeps the last 100.
public struct AlarmHistory: @unchecked Sendable {
    public struct Ring: Codable, Equatable, Identifiable, Sendable {
        public let id: UUID
        public let alarmID: UUID
        public let rangAt: Date
        /// When the challenge was met. Nil if it is not met.
        public var stoppedAt: Date?
        public var snoozes = 0
        public var cardsAnswered = 0
        public var cardsRight = 0

        public init(id: UUID = UUID(), alarmID: UUID, rangAt: Date) {
            self.id = id
            self.alarmID = alarmID
            self.rangAt = rangAt
        }
    }

    public static let key = "alarm.history"
    public static let limit = 100

    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public var rings: [Ring] {
        defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([Ring].self, from: $0) } ?? []
    }

    /// Adds the ring, or replaces the ring with the same id.
    public func save(_ ring: Ring) {
        var all = rings
        if let index = all.firstIndex(where: { $0.id == ring.id }) { all[index] = ring } else { all.append(ring) }
        defaults.set(try? JSONEncoder().encode(Array(all.suffix(Self.limit))), forKey: Self.key)
    }
}
