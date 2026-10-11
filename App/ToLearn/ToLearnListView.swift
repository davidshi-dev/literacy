import LiteracyKit
import SwiftData
import SwiftUI

/// Every collected word, newest first or most seen first. Mark words you know as familiar so
/// the learning phase shows them less often.
struct ToLearnListView: View {
    let services: AppServices
    /// A capture's new words: the list shows only these, with "Mark all Know" (001 FR-060).
    let captureWords: [String]?
    @State private var scope: [String]?
    @State private var query = ""
    @State private var loadedQuery = ""
    @State private var familiarity: Familiarity?
    @State private var sort: EntrySort = .newest
    @State private var items: [EntryListItem] = []
    @State private var total = 0
    @State private var undo: [(entry: VocabEntry, was: Familiarity)]?
    @State private var pendingDelete: EntryListItem?
    @State private var showSetup = false
    @State private var showAbout = false
    @AppStorage(DebugMode.key) private var debugMode = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var showReports = false
    @State private var showLanguages = false

    init(services: AppServices, captureWords: [String]? = nil) {
        self.services = services
        self.captureWords = captureWords
        _scope = State(initialValue: captureWords)
    }

    private var filtering: Bool { familiarity != nil || !query.isEmpty || scope != nil }

    var body: some View {
        NavigationStack {
            List {
                if scope != nil { captureBanner }
                Picker("Familiarity", selection: $familiarity) {
                    Text("All").tag(Familiarity?.none)
                    ForEach(Familiarity.allCases, id: \.self) { Text("\($0.rawValue)").tag(Optional($0)) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                NoVoiceNotice(services: services)

                ForEach(items) { item in
                    NavigationLink {
                        EntryDetailView(entry: item.entry, services: services, onChange: reload)
                    } label: {
                        EntryRow(item: item, services: services) { level in setFamiliarity(level, for: [item]) }
                    }
                    .swipeActions(edge: .leading) {
                        Button("Know", systemImage: "checkmark.circle") { setFamiliarity(.know, for: [item]) }
                            .tint(Familiarity.know.color)
                    }
                    .swipeActions(edge: .trailing) {
                        Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = item }
                    }
                }
            }
            .overlay {
                if items.isEmpty {
                    ContentUnavailableView(query.isEmpty ? "No words yet" : "No matches",
                                           systemImage: "character.book.closed",
                                           description: Text(query.isEmpty ? "Tap the camera, or press your Translate Screen shortcut, on any \(services.languages.learningName) text — its words are added here automatically." : ""))
                }
            }
            .navigationTitle(filtering ? "To Learn (\(items.count) of \(total))" : "To Learn (\(total))")
            .navigationSubtitle(services.languages.listName)
            // At the top, so the bottom belongs to the bar (002-viewing-capture FR-012).
            // At the top, so the bottom belongs to the bar (002-viewing-capture FR-012).
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: services.languages.language.searchPrompt)
            .confirmationDialog("Delete \(pendingDelete?.text ?? "") and everywhere it was seen?",
                                isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                                titleVisibility: .visible, presenting: pendingDelete) { item in
                Button("Delete", role: .destructive) {
                    try? services.store.delete(item.entry)
                    reload()
                }
            }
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
        // Coming back from a detail applies the filter again (FR-064); this also loads the list at first.
        .onAppear(perform: reload)
        .onDisappear { services.speaker.stop() }
        // Typing waits for a pause (FR-061); clearing the search does not.
        .task(id: query) {
            guard query != loadedQuery else { return }
            if !query.isEmpty { try? await Task.sleep(for: .milliseconds(200)) }
            if !Task.isCancelled { reload() }
        }
        .onChange(of: familiarity) { reload() }
        .onChange(of: sort) { reload() }
        .onChange(of: scope) { reload() }
        // The keyboard adds words while the app is in the background (004-keyboard-translate-and-capture FR-022).
        .onChange(of: scenePhase) { _, phase in if phase == .active { reload() } }
        // Each pair has its own list; the Languages sheet's dismissal doesn't fire onAppear.
        .onChange(of: services.languages.pair) { reload() }
    }

    /// The capture's new words, with the one-tap "Mark all Know" and its Undo (FR-060, FR-064).
    private var captureBanner: some View {
        Section {
            Text("New words from this capture").font(.subheadline.weight(.medium))
            if let undo {
                Button("Undo — \(undo.count) back to their level", systemImage: "arrow.uturn.backward") {
                    try? services.store.restore(undo)
                    patch(undo.map { ($0.entry.persistentModelID, $0.was) })
                    self.undo = nil
                }
            } else {
                Button("Mark all Know", systemImage: "checkmark.circle") { setFamiliarity(.know, for: items, offerUndo: true) }
            }
            Button("Show all words", systemImage: "list.bullet") { scope = nil; undo = nil }
        }
    }

    /// Changes levels without refetching: a row that no longer matches the filter stays until the filter
    /// or sort changes or the list is left (FR-064).
    private func setFamiliarity(_ level: Familiarity, for changed: [EntryListItem], offerUndo: Bool = false) {
        guard let previous = try? services.store.setFamiliarity(level, for: changed.map(\.entry)) else { return }
        patch(changed.map { ($0.id, level) })
        if offerUndo { undo = previous }
    }

    private func patch(_ levels: [(PersistentIdentifier, Familiarity)]) {
        let byID = Dictionary(levels, uniquingKeysWith: { $1 })
        for index in items.indices { if let level = byID[items[index].id] { items[index].familiarity = level } }
    }

    private func reload() {
        let language = services.languages.language
        let native = services.languages.native.minimalIdentifier
        loadedQuery = query
        items = ((try? services.store.entries(in: language, native: native, familiarity: familiarity,
                                              matching: query, sort: sort, words: scope)) ?? []).map(EntryListItem.init)
        total = (try? services.store.count(language: language.id, native: native)) ?? 0
    }
}

private struct EntryRow: View {
    let item: EntryListItem
    let services: AppServices
    let setFamiliarity: (Familiarity) -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(item.text).font(.title2)
                    Text(item.pronunciation).foregroundStyle(.secondary)
                }
                Text(item.gloss ?? "no definition")
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            SpeakButton(services: services, text: item.text, id: "entry:\(item.text)")
            Text("\(item.sightingCount)×").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            // Two taps from the list: open the menu, pick a level (spec SC-005).
            Menu {
                Picker("Familiarity", selection: Binding(get: { item.familiarity }, set: setFamiliarity)) {
                    ForEach(Familiarity.allCases, id: \.self) { Text("\($0.rawValue) · \($0.title)").tag($0) }
                }
            } label: {
                FamiliarityBadge(level: item.familiarity)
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
