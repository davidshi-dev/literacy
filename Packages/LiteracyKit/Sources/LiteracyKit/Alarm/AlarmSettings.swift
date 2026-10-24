import Foundation

/// One alarm (012-alarm-practice). `id` is also the system alarm's id.
public struct Alarm: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var hour: Int
    public var minute: Int
    /// Weekdays as `Calendar` numbers (1 Sunday ... 7 Saturday); empty rings once.
    public var repeatDays: Set<Int>
    public var label: String
    public var isOn: Bool

    public init(id: UUID = UUID(), hour: Int, minute: Int, repeatDays: Set<Int> = [], label: String = "", isOn: Bool = true) {
        self.id = id
        self.hour = hour
        self.minute = minute
        self.repeatDays = repeatDays
        self.label = label
        self.isOn = isOn
    }

    /// The next time it rings after now; nil while it is off.
    public func nextRing(clock: any WallClock) -> Date? {
        guard isOn else { return nil }
        return occurrences(clock: clock, direction: .forward).min()
    }

    /// The most recent time it was due before now, whether or not it is on.
    public func latestRing(clock: any WallClock) -> Date? {
        occurrences(clock: clock, direction: .backward).max()
    }

    private func occurrences(clock: any WallClock, direction: Calendar.SearchDirection) -> [Date] {
        let days: [Int?] = repeatDays.isEmpty ? [nil] : repeatDays.sorted()
        return days.compactMap {
            clock.calendar.nextDate(after: clock.now, matching: DateComponents(hour: hour, minute: minute, second: 0, weekday: $0),
                                    matchingPolicy: .nextTime, direction: direction)
        }
    }
}

/// Why an alarm cannot be changed: it is ringing, or will ring again until its challenge is met.
public struct AlarmLocked: Error, LocalizedError, Equatable {
    public var errorDescription: String? { AlarmSettings.lockedReason }
}

/// The alarms and which of them have a challenge pending, kept in the shared defaults as JSON.
public struct AlarmSettings: @unchecked Sendable {
    public static let alarmsKey = "alarm.alarms"
    public static let pendingKey = "alarm.pending"
    public static let neededKey = "alarm.cardsNeeded"
    public static let lockedReason = "This alarm keeps ringing until you answer its cards."

    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public var alarms: [Alarm] {
        defaults.data(forKey: Self.alarmsKey).flatMap { try? JSONDecoder().decode([Alarm].self, from: $0) } ?? []
    }

    private func save(_ alarms: [Alarm]) {
        defaults.set(try? JSONEncoder().encode(alarms), forKey: Self.alarmsKey)
    }

    // MARK: Pending challenges

    private var pending: Set<UUID> {
        get { Set((defaults.stringArray(forKey: Self.pendingKey) ?? []).compactMap(UUID.init(uuidString:))) }
        nonmutating set { defaults.set(newValue.map(\.uuidString).sorted(), forKey: Self.pendingKey) }
    }

    /// Why the alarm cannot be turned off, edited or deleted; nil when it can.
    public func lockReason(for id: UUID) -> String? { pending.contains(id) ? Self.lockedReason : nil }

    /// The alarms rang and their challenge is not met.
    public func markPending(_ ids: [UUID]) { pending.formUnion(ids) }

    public func clearPending(_ ids: [UUID]) {
        pending.subtract(ids)
        if pending.isEmpty { cardsNeeded = nil }
    }

    /// The alarms whose challenge is not met.
    public var pendingAlarmIDs: Set<UUID> { pending }

    /// Cards the pending challenge still needs (snoozes and Stops included); nil until one was counted. Kept here so a
    /// follow-up after the app was killed resumes it.
    public var cardsNeeded: Int? {
        get { defaults.object(forKey: Self.neededKey) as? Int }
        nonmutating set { defaults.set(newValue, forKey: Self.neededKey) }
    }

    /// The challenge was met: the alarms unlock, and a one-time alarm is spent.
    public func finishRing(_ ids: [UUID]) {
        clearPending(ids)
        save(alarms.map { alarm in
            var alarm = alarm
            if ids.contains(alarm.id), alarm.repeatDays.isEmpty { alarm.isOn = false }
            return alarm
        })
    }

    // MARK: Editing

    public func add(_ alarm: Alarm) { save(alarms + [alarm]) }

    public func update(_ alarm: Alarm) throws {
        try requireUnlocked(alarm.id)
        save(alarms.map { $0.id == alarm.id ? alarm : $0 })
    }

    public func setOn(_ id: UUID, _ isOn: Bool) throws {
        try requireUnlocked(id)
        save(alarms.map { alarm in
            var alarm = alarm
            if alarm.id == id { alarm.isOn = isOn }
            return alarm
        })
    }

    public func delete(_ id: UUID) throws {
        try requireUnlocked(id)
        save(alarms.filter { $0.id != id })
    }

    private func requireUnlocked(_ id: UUID) throws {
        if lockReason(for: id) != nil { throw AlarmLocked() }
    }
}
