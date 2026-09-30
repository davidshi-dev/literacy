import LiteracyKit
import SwiftUI

/// Every collected word, newest first or most seen first. Mark words you know as familiar so
/// the learning phase shows them less often.
struct ToLearnListView: View {
    let services: AppServices
    @State private var query = ""
    @State private var familiarity: Familiarity?
    @State private var sort: EntrySort = .newest
    @State private var entries: [VocabEntry] = []
    @State private var showSetup = false
    @State private var showAbout = false
    @AppStorage(DebugMode.key) private var debugMode = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var showReports = false
    @State private var showLanguages = false

    var body: some View {
        NavigationStack {
            List {
                Picker("Familiarity", selection: $familiarity) {
                    Text("All").tag(Familiarity?.none)
                    ForEach(Familiarity.allCases, id: \.self) { Text("\($0.rawValue)").tag(Optional($0)) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                NoVoiceNotice(services: services)

                ForEach(entries) { entry in
                    NavigationLink {
                        EntryDetailView(entry: entry, services: services, onChange: reload)
                    } label: {
                        EntryRow(entry: entry, services: services) { level in change { try services.store.setFamiliarity(level, for: entry) } }
                    }
                }
            }
            .overlay {
                if entries.isEmpty {
                    ContentUnavailableView(query.isEmpty ? "No words yet" : "No matches",
                                           systemImage: "character.book.closed",
                                           description: Text(query.isEmpty ? "Press your Translate Screen shortcut on any \(services.languages.learningName) text — its words are added here automatically." : ""))
                }
            }
            .navigationTitle("To Learn (\(entries.count))")
            .navigationSubtitle(services.languages.listName)
            .searchable(text: $query, prompt: services.languages.language.searchPrompt)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu("Sort", systemImage: "arrow.up.arrow.down") {
                        Picker("Sort", selection: $sort) {
                            Text("Newest").tag(EntrySort.newest)
                            Text("Most seen").tag(EntrySort.mostSeen)
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) { ReportButton(screen: "To Learn") }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("More", systemImage: "ellipsis.circle") {
                        Button("Reports", systemImage: "ladybug") { showReports = true }
                        Button("Languages", systemImage: "globe") { showLanguages = true }
                        Button("Setup", systemImage: "gearshape") { showSetup = true }
                        Button("About", systemImage: "info.circle") { showAbout = true }
                        Toggle("Debug mode", systemImage: "hammer", isOn: $debugMode)
                    }
                }
            }
            .sheet(isPresented: $showReports) { ReportsListView() }
            .sheet(isPresented: $showSetup) { SetupView(languages: services.languages, onDone: { showSetup = false }) }
            .sheet(isPresented: $showLanguages, onDismiss: reload) { LanguagesView(languages: services.languages, onNativeChange: services.warmUp) }
            .sheet(isPresented: $showAbout) { AboutView(attribution: services.languages.language.dictionaryAttribution) }
        }
        .onAppear(perform: reload)
        .onDisappear { services.speaker.stop() }
        .onChange(of: query) { reload() }
        .onChange(of: familiarity) { reload() }
        .onChange(of: sort) { reload() }
        // The keyboard adds words while the app is in the background (004-keyboard-translate-and-capture FR-022).
        .onChange(of: scenePhase) { _, phase in if phase == .active { reload() } }
        // Each pair has its own list; the Languages sheet's dismissal doesn't fire onAppear.
        .onChange(of: services.languages.pair) { reload() }
    }

    private func change(_ action: () throws -> Void) {
        try? action()
        reload()
    }

    private func reload() {
        entries = (try? services.store.entries(in: services.languages.language,
                                                  native: services.languages.native.minimalIdentifier, familiarity: familiarity, matching: query, sort: sort)) ?? []
    }
}

private struct EntryRow: View {
    let entry: VocabEntry
    let services: AppServices
    let setFamiliarity: (Familiarity) -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(entry.text).font(.title2)
                    Text(entry.readings.first?.pronunciation ?? "").foregroundStyle(.secondary)
                }
                Text(entry.readings.first?.definitions.first ?? "no definition")
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            SpeakButton(services: services, text: entry.text, id: "entry:\(entry.text)")
            Text("\(entry.sightingCount)×").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            // Two taps from the list: open the menu, pick a level (spec SC-005).
            Menu {
                Picker("Familiarity", selection: Binding(get: { entry.familiarity }, set: setFamiliarity)) {
                    ForEach(Familiarity.allCases, id: \.self) { Text("\($0.rawValue) · \($0.title)").tag($0) }
                }
            } label: {
                FamiliarityBadge(level: entry.familiarity)
            }
            .buttonStyle(.borderless)
        }
    }
}

struct FamiliarityBadge: View {
    let level: Familiarity

    var body: some View {
        Text(level.title)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(level.color.opacity(0.15), in: .capsule)
            .foregroundStyle(level.color)
    }
}

extension Familiarity {
    var title: String {
        switch self {
        case .unfamiliar: "Unfamiliar"
        case .recognize: "Recognize"
        case .know: "Know"
        case .confident: "Confident"
        case .fullyFamiliar: "Fully familiar"
        }
    }

    var color: Color {
        switch self {
        case .unfamiliar: .red
        case .recognize: .orange
        case .know: .yellow
        case .confident: .mint
        case .fullyFamiliar: .green
        }
    }
}
