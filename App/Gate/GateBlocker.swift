import DeviceActivity
import FamilyControls
import Foundation
import LiteracyKit
import ManagedSettings

/// A gated app as setup and the shield know it: the key the kit counts under, and its token to draw the app's name.
struct GatedApp: Identifiable, Equatable {
    let key: String
    let token: ApplicationToken?
    var id: String { key }
}

/// Shields the picked apps and lifts one for its allowed time (research R3). The app and the shield action
/// and monitor extensions share it. The extensions find a token again through the App Group.
protocol GateBlocking: Sendable {
    /// The picked apps, as last kept.
    var selection: FamilyActivitySelection { get }
    /// The picked apps that are gated.
    var apps: [GatedApp] { get }
    /// Apps picked beyond the system's limit on monitored activities. They are not gated.
    var ungatedCount: Int { get }
    /// Keeps the picked apps. It shields those that are not open and lifts the shield from those removed.
    func apply(_ selection: FamilyActivitySelection, isOpen: (String) -> Bool)
    /// Lifts the shield from an app and watches its usage. After `minutes` of use, the monitor shields the app again.
    /// Throws if the watch cannot start. The app then stays shielded.
    func lift(_ key: String, minutes: Int) throws
    /// Shields the app again.
    func shield(_ key: String)
}

extension GateBlocking {
    /// The allowed time of use is up (the monitor's callback, and the test stand-in's "Allowed time ends"). The kit closes
    /// the app, so its next open needs the next count, and the app is shielded.
    func timeUp(_ key: String, defaults: UserDefaults) {
        Gate(defaults: defaults).timeUp(for: key)
        shield(key)
    }
}

/// The app's token is not where setup kept it, so nothing could be lifted.
struct GateTokenMissing: Error {}

struct SystemGateBlocker: GateBlocking, @unchecked Sendable {
    /// The system allows this many activities at one time, one for each gated app.
    static let monitorLimit = 20
    static let selectionKey = "gate.selection"
    static let tokensKey = "gate.tokens"
    static var eventName: DeviceActivityEvent.Name { .init("gate") }

    private let defaults: UserDefaults
    private let store = ManagedSettingsStore(named: .init("gate"))
    private let center = DeviceActivityCenter()

    init(defaults: UserDefaults = AppGroup.defaults) { self.defaults = defaults }

    /// Each picked app's encoded token by key, in the App Group for the extensions.
    private var tokens: [String: Data] {
        get { (defaults.dictionary(forKey: Self.tokensKey) as? [String: Data]) ?? [:] }
        nonmutating set { defaults.set(newValue, forKey: Self.tokensKey) }
    }

    private func token(_ key: String) -> ApplicationToken? {
        tokens[key].flatMap { try? JSONDecoder().decode(ApplicationToken.self, from: $0) }
    }

    var selection: FamilyActivitySelection {
        defaults.data(forKey: Self.selectionKey).flatMap { try? JSONDecoder().decode(FamilyActivitySelection.self, from: $0) }
            ?? FamilyActivitySelection()
    }

    private var keys: [String] { tokens.keys.sorted() }
    var apps: [GatedApp] { keys.prefix(Self.monitorLimit).map { GatedApp(key: $0, token: token($0)) } }
    var ungatedCount: Int { max(0, keys.count - Self.monitorLimit) }

    func apply(_ selection: FamilyActivitySelection, isOpen: (String) -> Bool) {
        defaults.set(try? JSONEncoder().encode(selection), forKey: Self.selectionKey)
        let encoder = JSONEncoder()
        var picked: [String: Data] = [:]
        for token in selection.applicationTokens {
            if let data = try? encoder.encode(token), let key = GateAppKey.key(for: token) { picked[key] = data }
        }
        let removed = Set(tokens.keys).subtracting(picked.keys)
        tokens = picked
        center.stopMonitoring(removed.map { DeviceActivityName($0) })
        // Closed apps are shielded. Open apps and apps over the limit are not.
        store.shield.applications = Set(apps.map(\.key).filter { !isOpen($0) }.compactMap(token))
    }

    func lift(_ key: String, minutes: Int) throws {
        guard let token = token(key) else { throw GateTokenMissing() }
        // The watch starts now and runs for one day, one time. Its usage count continues after midnight,
        // so it counts every minute of the day. The next pass starts the watch again and resets the count.
        let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        let now = Date()
        let day = DeviceActivitySchedule(intervalStart: Calendar.current.dateComponents(parts, from: now),
                                         intervalEnd: Calendar.current.dateComponents(parts, from: now.addingTimeInterval(86_400)),
                                         repeats: false)
        let event = DeviceActivityEvent(applications: [token], threshold: DateComponents(minute: minutes))
        // Watch first, then lift. If an extension stops between the two steps, the app stays blocked. It is never open and unwatched.
        try center.startMonitoring(DeviceActivityName(key), during: day, events: [Self.eventName: event])
        store.shield.applications?.remove(token)
    }

    func shield(_ key: String) {
        guard let token = token(key) else { return }
        store.shield.applications = (store.shield.applications ?? []).union([token])
    }
}
