import Foundation

/// One alarm. `id` is also the system alarm's id.
public struct Alarm: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var hour: Int
    public var minute: Int
    /// Weekdays as `Calendar` numbers (1 Sunday ... 7 Saturday). Empty rings once.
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

    /// The next time it rings after now. Nil if it is off.
    public func nextRing(clock: any WallClock) -> Date? {
        guard isOn else { return nil }
        return occurrences(clock: clock, direction: .forward).min()
    }

    /// The most recent time it was due before now, on or off.
    public func latestRing(clock: any WallClock) -> Date? {
        occurrences(clock: clock, direction: .backward).max()
    }

    /// The next ring of each repeat day (one date for a one-time alarm). Empty if it is off.
    func nextRings(clock: any WallClock) -> [Date] { isOn ? occurrences(clock: clock, direction: .forward) : [] }

    private func occurrences(clock: any WallClock, direction: Calendar.SearchDirection) -> [Date] {
        let days: [Int?] = repeatDays.isEmpty ? [nil] : repeatDays.sorted()
        return days.compactMap {
            clock.calendar.nextDate(after: clock.now, matching: DateComponents(hour: hour, minute: minute, second: 0, weekday: $0),
                                    matchingPolicy: .nextTime, direction: direction)
        }
    }
}

/// Why an alarm cannot change: it rings now, or it will ring again until its challenge is met.
public struct AlarmLocked: Error, LocalizedError, Equatable {
    public var errorDescription: String? { AlarmSettings.lockedReason }
}

/// The alarms and the alarms with a pending challenge, kept in the shared defaults as JSON.
public struct AlarmSettings: @unchecked Sendable {
    public static let alarmsKey = "alarm.alarms"
    public static let pendingKey = "alarm.pending"
    public static let neededKey = "alarm.cardsNeeded"
    public static let testKey = "alarm.testRings"
    public static let warnedKey = "alarm.warned"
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

    /// The alarms whose challenge is not met.
    public private(set) var pendingAlarmIDs: Set<UUID> {
        get { Set((defaults.stringArray(forKey: Self.pendingKey) ?? []).compactMap(UUID.init(uuidString:))) }
        nonmutating set { defaults.set(newValue.map(\.uuidString).sorted(), forKey: Self.pendingKey) }
    }

    /// Why the alarm cannot be turned off, edited or deleted. Nil if it can.
    public func lockReason(for id: UUID) -> String? { pendingAlarmIDs.contains(id) ? Self.lockedReason : nil }

    /// The alarms rang and their challenge is not met.
    public func markPending(_ ids: [UUID]) { pendingAlarmIDs.formUnion(ids) }

    public func clearPending(_ ids: [UUID]) {
        pendingAlarmIDs.subtract(ids)
        if pendingAlarmIDs.isEmpty { cardsNeeded = nil }
    }

    /// Cards that the pending challenge still needs (snoozes included). Nil until a card is counted. It is kept here so a
    /// follow-up after the app stopped continues it.
    public var cardsNeeded: Int? {
        get { defaults.object(forKey: Self.neededKey) as? Int }
        nonmutating set { defaults.set(newValue, forKey: Self.neededKey) }
    }

    /// The challenge was met. The alarms unlock, and a one-time alarm is finished.
    public func finishRing(_ ids: [UUID]) {
        clearPending(ids)
        let tests = testRings
        testRings = tests.subtracting(ids)
        for id in ids where !tests.contains(id) { modify(id) { if $0.repeatDays.isEmpty { $0.isOn = false } } }
    }

    /// The rings held for each alarm in a ring episode that are not counted yet. They sound with the app away, so the dates are kept here.
    public var heldRings: [UUID: [Date]] {
        get {
            let stored = defaults.dictionary(forKey: "alarm.heldRings") as? [String: [Double]] ?? [:]
            return Dictionary(uniqueKeysWithValues: stored.compactMap { key, times in UUID(uuidString: key).map { ($0, times.map { Date(timeIntervalSince1970: $0) }) } })
        }
        nonmutating set { defaults.set(Dictionary(uniqueKeysWithValues: newValue.map { ($0.key.uuidString, $0.value.map(\.timeIntervalSince1970)) }), forKey: "alarm.heldRings") }
    }

    /// The occurrences whose chain was held before they rang: only these rang with the app away.
    public var chained: [UUID: [Date]] {
        get {
            let stored = defaults.dictionary(forKey: "alarm.chained") as? [String: [Double]] ?? [:]
            return Dictionary(uniqueKeysWithValues: stored.compactMap { key, times in UUID(uuidString: key).map { ($0, times.map { Date(timeIntervalSince1970: $0) }) } })
        }
        nonmutating set { defaults.set(Dictionary(uniqueKeysWithValues: newValue.map { ($0.key.uuidString, $0.value.map(\.timeIntervalSince1970)) }), forKey: "alarm.chained") }
    }

    /// Alarms whose pending ring is a test: meeting it leaves the alarm (its on state and schedule) as it was.
    public var testRings: Set<UUID> {
        get { Set((defaults.stringArray(forKey: Self.testKey) ?? []).compactMap(UUID.init(uuidString:))) }
        nonmutating set { defaults.set(newValue.map(\.uuidString).sorted(), forKey: Self.testKey) }
    }

    /// "id:problem" of each warning sent while its problem lasts.
    public var warned: Set<String> {
        get { Set(defaults.stringArray(forKey: Self.warnedKey) ?? []) }
        nonmutating set { defaults.set(newValue.sorted(), forKey: Self.warnedKey) }
    }

    // MARK: Editing

    public func add(_ alarm: Alarm) { save(alarms + [alarm]) }

    public func update(_ alarm: Alarm) throws {
        try requireUnlocked(alarm.id)
        save(alarms.map { $0.id == alarm.id ? alarm : $0 })
    }

    public func setOn(_ id: UUID, _ isOn: Bool) throws {
        try requireUnlocked(id)
        modify(id) { $0.isOn = isOn }
    }

    private func modify(_ id: UUID, _ body: (inout Alarm) -> Void) {
        save(alarms.map { alarm in
            var alarm = alarm
            if alarm.id == id { body(&alarm) }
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

/// The backup notifications of an alarm ("Your alarm didn't ring"): one dated, one-time request per upcoming
/// occurrence, a minute after its ring. The app only hands them to UserNotifications.
public struct AlarmBackup: Equatable, Sendable {
    /// One per weekday, so one request replaces that weekday's earlier one.
    public let id: String
    public let date: Date
    /// The full date (year to minute) of `date`: a weekday-only trigger would match today's ring again.
    public let components: DateComponents

    public static let prefix = "alarm-backup-"
    /// How long after a ring the follow-up and the backup come; shared with AlarmCoordinator.
    public static let followUpDelay: TimeInterval = 60

    public static func idPrefix(_ alarmID: UUID) -> String { "\(prefix)\(alarmID)-" }

    public static func requests(for alarm: Alarm, clock: any WallClock) -> [AlarmBackup] {
        alarm.nextRings(clock: clock).map { ring in
            let date = ring.addingTimeInterval(followUpDelay)
            return AlarmBackup(id: idPrefix(alarm.id) + "\(clock.calendar.component(.weekday, from: ring))", date: date,
                               components: clock.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date))
        }
    }
}
