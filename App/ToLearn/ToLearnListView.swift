import LiteracyKit
import SwiftData
import SwiftUI

/// Each collected word, newest first or most seen first. Mark known words as familiar so
/// the learning phase shows them less often.
struct ToLearnListView: View {
    let services: AppServices
    /// To Learn, or the Learned list (fully familiar words) opened from it. It is the same screen with another range of levels.
    let list: WordList
    /// A capture's new words. The list shows only these, with "Mark all Know".
    let captureWords: [String]?
    @State private var scope: [String]?
    @State private var query = ""
    @State private var loadedQuery = ""
    @State private var searchedQuery = ""
    @State private var familiarity: Familiarity?
    @State private var sort: EntrySort = .mostSeen
    @State private var items: [EntryListItem] = []
    @State private var total = 0
    @State private var learnedTotal = 0
    @State private var loading: Task<Void, Never>?
    @State private var undo: [MemorySnapshot]?
    /// A bulk store job is in progress. The next tap waits for it, so Undo always holds the levels from before the first job.
    @State private var changing = false
    @State private var pendingDelete: EntryListItem?
    @State private var showSetup = false
    @State private var showAbout = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showReports = false
    @State private var showLanguages = false
    @State private var startLevel = StartLevel(defaults: AppGroup.defaults).level
    @State private var themes = StartLevel(defaults: AppGroup.defaults).themes
    @State private var themeNames: [String] = []   // it reads off the main actor because it is a dictionary query

    init(services: AppServices, captureWords: [String]? = nil, list: WordList = .toLearn) {
        self.services = services
        self.list = list
        self.captureWords = captureWords
        _scope = State(initialValue: captureWords)
    }

    private var filtering: Bool { familiarity != nil || !query.isEmpty || scope != nil }

    private var learned: Bool { list == .learned }
    private var name: String { learned ? "Learned" : "To Learn" }

    /// The level where new words start. Hidden if the language has no level list.
    @ViewBuilder private var startLevelPicker: some View {
        let language = services.languages.language
        if scope == nil, !language.startLevels.isEmpty {
            Picker("Start new words from", selection: $startLevel) {
                ForEach(language.startLevels, id: \.self) { Text(language.levelLabel($0) ?? "").tag($0) }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("start-level-picker")
            .onChange(of: startLevel) { StartLevel(defaults: AppGroup.defaults).level = startLevel }
        }
    }

    /// The themes whose words share the new words with the level order. Hidden if the language has no theme list.
    @ViewBuilder private var themePicker: some View {
        let names = themeNames
        if scope == nil, !names.isEmpty {
            Menu {
                ForEach(names, id: \.self) { name in
                    Toggle(name.firstCapitalized, isOn: Binding(
                        get: { themes.contains(name) },
                        set: { on in
                            themes = on ? themes + [name] : themes.filter { $0 != name }
                            StartLevel(defaults: AppGroup.defaults).themes = themes
                        }))
                }
            } label: {
                LabeledContent("Themes", value: themes.isEmpty ? "None" : themes.map(\.firstCapitalized).joined(separator: ", "))
            }
            .accessibilityIdentifier("theme-picker")
        }
    }

    @ViewBuilder private var filterRows: some View {
        if !learned {
            startLevelPicker
            themePicker
            Picker("Familiarity", selection: $familiarity) {
                Text("All").tag(Familiarity?.none)
                ForEach(Familiarity.allCases.filter { list.levels.contains($0.rawValue) }, id: \.self) {
                    Text("\($0.rawValue)").tag(Optional($0))
                }
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            NoVoiceNotice(services: services)
            if query.isEmpty {
                NavigationLink("Learned (\(learnedTotal))", value: LearnedList())
                    .accessibilityIdentifier("learned-link")
            }
        }
    }

    /// A row opened. Each list registers its own destination, with its own value type. Every push is by value: a view pushed by a closure link breaks value links inside it.
    private struct Opened: Hashable { let id: PersistentIdentifier; let level: Int? }
    private struct OpenedLearned: Hashable { let opened: Opened }
    private struct LearnedList: Hashable {}

    /// Fetched when a row is opened, not when it is drawn.
    @ViewBuilder private func openedDetail(_ opened: Opened) -> some View {
        if let entry = try? services.store.entries(withIDs: [opened.id]).first {
            EntryDetailView(entry: entry, services: services, onChange: reload, level: opened.level)
                .aboveTheBar()
                .onAppear { services.events.record(UsageEvents.entryOpened.name) }
        }
    }

    @ViewBuilder private func rowLink(_ item: EntryListItem, @ViewBuilder label: () -> some View) -> some View {
        if learned { NavigationLink(value: OpenedLearned(opened: Opened(id: item.id, level: item.level)), label: label) }
        else { NavigationLink(value: Opened(id: item.id, level: item.level), label: label) }
    }

    private var screen: some View {
            List {
                if scope != nil { captureBanner }
                filterRows
                if items.isEmpty {
                    ContentUnavailableView(query.isEmpty ? (learned ? "No fully familiar words yet" : "No words yet") : "No matches",
                                           systemImage: "character.book.closed",
                                           description: Text(query.isEmpty && !learned ? "Tap the camera, or press your Translate Screen shortcut, on any \(services.languages.learningName) text — its words are added here automatically." : ""))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }

                ForEach(items) { item in
                    rowLink(item) {
                        EntryRow(item: item, services: services) { level in setFamiliarity(level, for: [item], action: "setLevel") }
                    }
                    .swipeActions(edge: .leading) {
                        Button("Know", systemImage: "checkmark.circle") { setFamiliarity(.know, for: [item], action: "know") }
                            .tint(Familiarity.know.color)
                    }
                    .swipeActions(edge: .trailing) {
                        Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = item }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) { undoToast }
            .aboveTheBar()
            .navigationTitle(filtering ? "\(name) (\(items.count) of \(total))" : "\(name) (\(total))")
            .navigationSubtitle(services.languages.listName)
            // At the top, so the bar can use the bottom. The language's prompt is too long for the field at
            // accessibility sizes.
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: typeSize.isAccessibilitySize ? "Search" : services.languages.language.searchPrompt)
            .confirmationDialog("Delete \(pendingDelete?.text ?? "") and everywhere it was seen?",
                                isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                                titleVisibility: .visible, presenting: pendingDelete) { item in
                Button("Delete", role: .destructive) {
                    if let entry = try? services.store.entries(withIDs: [item.id]).first {
                        if (try? services.store.delete(entry)) != nil { services.events.record(UsageEvents.entryDeleted.name) }
                    }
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
                ToolbarItem(placement: .topBarTrailing) { ReportButton(screen: name) }
                ToolbarItem(placement: .topBarTrailing) {
                    if !learned { Button("Reports", systemImage: "tray.full") { showReports = true } }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if !learned { Menu("More", systemImage: "ellipsis.circle") {
                        Button("Languages", systemImage: "globe") { showLanguages = true }
                        Button("Setup", systemImage: "gearshape") { showSetup = true }
                        Button("About", systemImage: "info.circle") { showAbout = true }
                    } }
                }
            }
            .sheet(isPresented: $showReports) { ReportsListView() }
            .sheet(isPresented: $showSetup) { SetupView(services: services,
                                                           onWordHoursChange: services.wordPlanChanged, onDone: { showSetup = false }) }
            .sheet(isPresented: $showLanguages, onDismiss: reload) { LanguagesView(languages: services.languages, onNativeChange: services.warmUp) }
            .sheet(isPresented: $showAbout) { AboutView(credits: services.languages.language.credits) }
            // When the user returns from a detail or from Learned, this applies the filter again. It also loads the list the first time.
            .onAppear(perform: reload)
    }

    var body: some View {
        Group {
            if learned { screen.navigationDestination(for: OpenedLearned.self) { openedDetail($0.opened) } } else {
                NavigationStack {
                    screen
                        .navigationDestination(for: Opened.self) { openedDetail($0) }
                        .navigationDestination(for: LearnedList.self) { _ in ToLearnListView(services: services, list: .learned) }
                }
            }
        }
        .onDisappear { services.speaker.stop() }
        .task(id: services.languages.language.id) {
            let language = services.languages.language
            themeNames = await Task.detached { language.themeNames }.value
        }
        // Typing waits for a pause. Clearing the search does not.
        .task(id: query) {
            guard query != loadedQuery else { return }
            if !query.isEmpty { try? await Task.sleep(for: .milliseconds(200)) }
            if !Task.isCancelled { reload() }
        }
        .onChange(of: familiarity) {
            if let familiarity { services.events.record(UsageEvents.listFiltered.name, ["familiarity": .choice(String(familiarity.rawValue))]) }
            reload()
        }
        .onChange(of: sort) { reload() }
        .onChange(of: scope) { reload() }
        // The keyboard adds words while the app is in the background.
        .onChange(of: scenePhase) { _, phase in if phase == .active { reload() } }
        // Each pair has its own list. Dismissing the Languages sheet does not call onAppear.
        .onChange(of: services.languages.pair) { reload() }
    }

    /// The capture's new words: the one-tap "Mark all Know" and a close that leaves the scope.
    private var captureBanner: some View {
        Section {
            HStack {
                Button("Mark all Know", systemImage: "checkmark.circle") { setFamiliarity(.know, for: items, action: "markAllKnow", offerUndo: true) }
                    .disabled(undo != nil)
                Spacer()
                Button { scope = nil; undo = nil } label: { Image(systemName: "xmark.circle.fill") }
                    .accessibilityLabel("Show all words")
                    .accessibilityIdentifier("capture-scope-close")
            }
            .buttonStyle(.borderless)
        }
    }

    /// Offered after Mark all Know; goes away by itself after 8 seconds (not while VoiceOver is running).
    @ViewBuilder private var undoToast: some View {
        if let undo {
            HStack {
                Text("\(undo.count) marked Know").foregroundStyle(.secondary)
                Spacer()
                Button("Undo", systemImage: "arrow.uturn.backward") {
                    guard !changing else { return }
                    changing = true
                    Task {
                        defer { changing = false }
                        guard (try? await services.store.restore(undo)) != nil else { return }
                        self.undo = nil
                        services.events.record(UsageEvents.triageTaken.name, ["action": .choice("undo")])
                        patch(undo.map { ($0.entryID, $0.familiarity) })
                    }
                }
                .accessibilityIdentifier("undo-toast")
            }
            .padding().background(.bar, in: RoundedRectangle(cornerRadius: 12)).padding()
            .task {
                AccessibilityNotification.Announcement("\(undo.count) marked Know. Undo available").post()
                // VoiceOver users are not timed out: the toast stays until Undo or the scope is closed.
                guard !UIAccessibility.isVoiceOverRunning else { return }
                try? await Task.sleep(for: .seconds(8)); if !Task.isCancelled { self.undo = nil }
            }
        }
    }

    /// Changes levels without a new fetch. A row that does not match the filter again stays until the filter
    /// or sort changes, or the user leaves the list.
    private func setFamiliarity(_ level: Familiarity, for changed: [EntryListItem], action: String, offerUndo: Bool = false) {
        guard !changing else { return }
        changing = true
        Task {
            defer { changing = false }
            guard let previous = try? await services.store.setFamiliarity(level, forIDs: changed.map(\.id)) else { return }
            patch(changed.map { ($0.id, level) })
            services.events.record(UsageEvents.triageTaken.name, ["action": .choice(action)])
            if offerUndo { undo = previous }
        }
    }

    private func patch(_ levels: [(PersistentIdentifier, Familiarity)]) {
        let byID = Dictionary(levels, uniquingKeysWith: { $1 })
        for index in items.indices { if let level = byID[items[index].id] { items[index].familiarity = level } }
    }

    /// Fetches, matches and builds the rows off the main actor. A newer reload replaces a running one.
    private func reload() {
        let language = services.languages.language
        let native = services.languages.native.minimalIdentifier
        loadedQuery = query
        loading?.cancel()
        loading = Task {
            await services.collectWordsDue()   // the words shown so far are in the list before it reads
            let found = try? await services.store.listItems(in: language, native: native, list: list, familiarity: familiarity,
                                                            matching: query, sort: sort, words: scope)
            guard !Task.isCancelled else { return }
            items = found ?? []
            if !query.isEmpty, query != searchedQuery {   // one event for each search, not for each reload
                services.events.record(UsageEvents.listSearched.name, ["results": .number(Double(items.count))])
            }
            searchedQuery = query
            total = (try? services.store.count(language: language.id, native: native, list: list)) ?? 0
            if !learned { learnedTotal = (try? services.store.count(language: language.id, native: native, list: .learned)) ?? 0 }
        }
    }
}

private struct EntryRow: View {
    let item: EntryListItem
    let services: AppServices
    let setFamiliarity: (Familiarity) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    /// At accessibility sizes the word, its reading and its meaning each have a line, and the controls move
    /// below them, so nothing is clipped (the audit checks this at the largest size).
    private var large: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        if large {
            VStack(alignment: .leading, spacing: 8) {
                words
                HStack { controls }
            }
        } else {
            HStack {
                words
                Spacer()
                controls
            }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            if large {
                Text(item.text).font(.title2)
                Text(item.pronunciation).foregroundStyle(.secondary)
            } else {
                HStack(alignment: .firstTextBaseline) {
                    Text(item.text).font(.title2)
                    Text(item.pronunciation).foregroundStyle(.secondary)
                }
            }
            Text(item.gloss ?? "no definition")
                .font(.subheadline).foregroundStyle(.secondary).lineLimit(large ? nil : 1)
            if let label { Text(label).font(.caption).foregroundStyle(.secondary).accessibilityIdentifier("entry-level") }
        }
    }

    private var label: String? { services.languages.language.levelLabel(item.level) }

    @ViewBuilder private var controls: some View {
        SpeakButton(services: services, text: item.text, id: "entry:\(item.text)")
        Text("\(item.sightingCount)×").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        // Two taps from the list: open the menu, pick a level.
        Menu {
            Picker("Familiarity", selection: Binding(get: { item.familiarity }, set: { setFamiliarity($0) })) {
                ForEach(Familiarity.allCases, id: \.self) { Text("\($0.rawValue) · \($0.title)").tag($0) }
            }
        } label: {
            FamiliarityBadge(level: item.familiarity)
        }
        .buttonStyle(.borderless)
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

private extension String {
    /// "shopping and money" becomes "Shopping and money" (`capitalized` would raise every word).
    var firstCapitalized: String { prefix(1).uppercased() + dropFirst() }
}
