#if DEBUG
import FamilyControls
import LiteracyKit
import SwiftUI

/// The phone's Screen Time permission as `-uitest-gate` says (016-app-gate-practice; the simulator has no Family Controls).
/// `on` is already allowed; `ask` is not asked yet and the ask is allowed; `refused` is not asked yet, the first ask is
/// refused and the next one allowed, so a flow sees the notice and asks again.
@MainActor
final class FakeGateAuthorization: GateAuthorizing {
    private var refusesNext: Bool
    private(set) var access: GateAccess

    init(mode: String) {
        access = ["ask", "refused"].contains(mode) ? .notAsked : .on
        refusesNext = mode == "refused"
    }

    func request() async {
        if refusesNext {
            refusesNext = false
            access = .off(reason: "Screen Time access was refused or taken back. Ask again, or allow it in Settings → Screen Time.", canAsk: true)
        } else {
            access = .on
        }
    }
}

/// Picks two fixed apps (the system's picker cannot be driven) and records what the real blocker would have done: which
/// apps are shielded and each lift with its minutes. The apps are also kept where the real blocker keeps its tokens
/// (empty), so the deck refill and the shield read them as they would read real ones.
final class RecordingGateBlocker: GateBlocking, @unchecked Sendable {
    static let fixedApps = ["Test app one", "Test app two"]

    private let lock = NSLock()
    private var shielded = Set<String>()
    private var lifts: [String] = []
    private let defaults: UserDefaults
    private var failsNextLift: Bool

    struct LiftFailed: Error {}

    /// `failsFirstLift`: the phone would not lift the first block it is asked to (`-uitest-gate unlock-failing`); later ones work.
    init(defaults: UserDefaults = AppGroup.defaults, failsFirstLift: Bool = false) {
        self.defaults = defaults
        failsNextLift = failsFirstLift
    }

    private func locked<T>(_ body: () throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body()
    }

    var selection: FamilyActivitySelection { FamilyActivitySelection() }
    var apps: [GatedApp] {
        ((defaults.dictionary(forKey: SystemGateBlocker.tokensKey) as? [String: Data]) ?? [:]).keys.sorted()
            .map { GatedApp(key: $0, token: nil) }
    }
    var ungatedCount: Int { 0 }

    /// Whatever the picker would hand over, the two fixed apps are gated and, unless open, shielded.
    func apply(_ selection: FamilyActivitySelection, isOpen: (String) -> Bool) {
        defaults.set(Dictionary(uniqueKeysWithValues: Self.fixedApps.map { ($0, Data()) }), forKey: SystemGateBlocker.tokensKey)
        locked { shielded = Set(Self.fixedApps.filter { !isOpen($0) }) }
    }

    func lift(_ key: String, minutes: Int) throws {
        try locked {
            if failsNextLift {
                failsNextLift = false
                throw LiftFailed()
            }
            shielded.remove(key)
            lifts.append("\(key):\(minutes)")
        }
    }

    func shield(_ key: String) { locked { _ = shielded.insert(key) } }

    func isShielded(_ key: String) -> Bool { locked { shielded.contains(key) } }

    /// Every lift so far, as `app:minutes`.
    var lifted: [String] { locked { lifts } }
}

/// What the blocking screen draws, drawn in the app so a flow can answer cards as on the real screen: the same
/// `GateShieldContent`, and taps handed to `Gate.tap` with the recording blocker. "More" opens the other meanings, as
/// on the system's screen. "Allowed time ends" is what the monitor does when the time is up (`GateBlocking.timeUp`): the kit closes the app and it is shielded again.
struct GateTestShield: View {
    let app: String
    let blocker: RecordingGateBlocker
    let errors: ErrorReporter
    @State private var showingMore = false
    @State private var redraws = 0

    var body: some View {
        let gate = Gate(defaults: AppGroup.defaults)
        let content = gate.content(for: app)
        let _ = redraws
        List {
            if blocker.isShielded(app) {
                Section {
                    Text(content.title).font(.title2).accessibilityIdentifier("gate-shield-title")
                    VStack(alignment: .leading) {   // each line its own text: the audit reads a text with a line break as clipped
                        ForEach(Array(content.subtitle.split(separator: "\n").enumerated()), id: \.offset) { Text($0.element) }
                    }
                    .accessibilityElement(children: .combine).accessibilityIdentifier("gate-shield-subtitle")
                    if let primary = content.primary {
                        Button(primary) { tap(.primary) }.accessibilityIdentifier("gate-shield-primary")
                    }
                    if let secondary = content.secondary {
                        Button(secondary) { showingMore.toggle() }.accessibilityIdentifier("gate-shield-more")
                    }
                    if showingMore {
                        ForEach(Array(content.others.enumerated()), id: \.offset) { index, meaning in
                            Button(meaning) { tap(.more(index)) }.accessibilityIdentifier("gate-shield-other-\(index)")
                        }
                    }
                }
            } else {
                Text("\(app) is open").accessibilityIdentifier("gate-shield-open")
            }
            Section {
                Button("Allowed time ends") {
                    blocker.timeUp(app, defaults: AppGroup.defaults)
                    redraws += 1
                }
                .accessibilityIdentifier("gate-time-ends")
                Text(blocker.lifted.joined(separator: ", ")).accessibilityIdentifier("gate-lifts")
            }
        }
        .navigationTitle(app)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func tap(_ tap: GateTap) {
        Gate(defaults: AppGroup.defaults).tap(tap, for: app, errors: errors) { try blocker.lift(app, minutes: $0) }
        showingMore = false
        redraws += 1
    }
}
#endif
