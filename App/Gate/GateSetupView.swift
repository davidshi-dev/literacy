import FamilyControls
import LiteracyKit
import SwiftUI

/// Setup for the app gate (016-app-gate-practice, story 1): the phone's permission, the gated apps, the allowed time and
/// each app's cards for its next open today. The rules are the kit's `Gate`; the system pieces sit behind two protocols.
struct GateSetupView: View {
    let services: AppServices
    let authorization: any GateAuthorizing
    let blocker: any GateBlocking
    private let gate = Gate(defaults: AppGroup.defaults)
    private let settings = GateSettings(defaults: AppGroup.defaults)

    @State private var access: GateAccess
    @State private var apps: [GatedApp]
    @State private var selection: FamilyActivitySelection
    @State private var picking = false
    @State private var minutes: Int
    /// Counts the deck refills, so each app's cards are read again.
    @State private var refills = 0

    init(services: AppServices, authorization: (any GateAuthorizing)? = nil, blocker: (any GateBlocking)? = nil) {
        var authorization = authorization ?? SystemGateAuthorization()
        var blocker = blocker ?? SystemGateBlocker()
        #if DEBUG
        if let fake = UITestProfile.gateAuthorization, let recording = UITestProfile.gateBlocker {
            (authorization, blocker) = (fake, recording)
        }
        #endif
        self.services = services
        self.authorization = authorization
        self.blocker = blocker
        _access = State(initialValue: authorization.access)
        _apps = State(initialValue: blocker.apps)
        _selection = State(initialValue: blocker.selection)
        _minutes = State(initialValue: GateSettings(defaults: AppGroup.defaults).allowedMinutes)
    }

    var body: some View {
        List {
            Section {
                Text("To open an app you chose, answer some word cards first: 5 right answers, then 5 more each time you open it again today. It stays open for the time below, then asks again.")
            }
            if access == .notAsked {
                Section {
                    Text("Blocking apps needs the phone's Screen Time access. Nothing is blocked until you turn it on.")
                    Button("Turn on app blocking") { Task { await ask() } }.accessibilityIdentifier("gate-turn-on")
                }
            } else if case .off(let reason, let canAsk) = access {
                Section {
                    Text("App blocking is off").font(.headline)
                    Text(reason)
                    if canAsk {
                        Button("Ask again") { Task { await ask() } }.accessibilityIdentifier("gate-ask-again")
                    }
                }
            } else {
                Section("Apps") {
                    Button(apps.isEmpty ? "Choose apps" : "Add or remove apps") { choose() }
                        .accessibilityIdentifier("gate-choose-apps")
                    ForEach(apps) { app in
                        VStack(alignment: .leading, spacing: 4) {
                            if let token = app.token { Label(token) } else { Text(app.key) }
                            if gate.unlockFailed(for: app.key) {
                                Label("Couldn't be opened after the last cards. It opens the next time Literacy is opened, once app blocking works.",
                                      systemImage: "exclamationmark.triangle").font(.footnote)
                            }
                            Text(nextCards(for: app))
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                        #if DEBUG
                        if let recording = blocker as? RecordingGateBlocker {
                            NavigationLink("Test shield: \(app.key)") {
                                GateTestShield(app: app.key, blocker: recording, errors: services.errorReporter)
                                    .aboveTheBar()
                            }
                            .accessibilityIdentifier("gate-test-shield-\(app.key)")
                        }
                        #endif
                    }
                    if blocker.ungatedCount > 0 {
                        Text("The system blocks at most \(SystemGateBlocker.monitorLimit) apps. \(blocker.ungatedCount) of the apps you chose are not blocked.")
                            .font(.footnote)
                    }
                }
                Section {
                    Picker("Open for", selection: Binding(get: { minutes }, set: {
                        settings.allowedMinutes = $0
                        minutes = settings.allowedMinutes
                    })) {
                        ForEach(GateSettings.choices, id: \.self) { Text("\($0) minutes").tag($0) }
                    }
                    .accessibilityIdentifier("gate-allowed-time")
                } footer: {
                    Text("How long every blocked app stays open after its cards.")
                }
            }
        }
        .navigationTitle("Block apps")
        .navigationBarTitleDisplayMode(.inline)
        .familyActivityPicker(isPresented: $picking, selection: $selection)
        .onChange(of: selection) { _, new in keep(new) }
        .task {   // an app whose last pass could not lift the block is tried again whenever setup is opened
            await services.refreshGate(blocker: blocker)
            refills += 1
        }
    }

    private func choose() {
        #if DEBUG
        // The simulator cannot drive the system's picker: the stand-in blocker keeps its fixed apps.
        if blocker is RecordingGateBlocker { return keep(selection) }
        #endif
        picking = true
    }

    private func keep(_ selection: FamilyActivitySelection) {
        blocker.apply(selection, isOpen: gate.isOpen)
        apps = blocker.apps
        Task {
            await services.refreshGate(blocker: blocker)
            refills += 1
        }
    }

    private func ask() async {
        await authorization.request()
        access = authorization.access
    }

    /// The first words listed under an app; the count says how many cards the next open needs.
    private static let listedWords = 3

    /// How many cards the app needs at its next open today, and the first few words among them that are ready.
    private func nextCards(for app: GatedApp) -> String {
        _ = refills
        let needed = gate.ledger.state(for: app.key).remaining
        let count = "Next open: \(needed) \(needed == 1 ? "card" : "cards")"
        let words = gate.upcoming(for: app.key).prefix(Self.listedWords).map(\.word)
        if words.isEmpty { return count + ", none ready yet." }
        return count + ", starting with " + words.joined(separator: "  ")
    }
}
