import LiteracyKit
import SwiftUI

/// Every saved word, newest first. Words are never deleted: push them back a tier
/// (Now → Later → Rarely) so the learning phase shows them less often.
struct ToLearnListView: View {
    let services: AppServices
    @State private var query = ""
    @State private var tier: PriorityTier?
    @State private var entries: [VocabEntry] = []
    @State private var showSetup = false
    @State private var showAbout = false
    @State private var showReports = false
    @State private var showLanguages = false

    var body: some View {
        NavigationStack {
            List {
                Picker("Tier", selection: $tier) {
                    Text("All").tag(PriorityTier?.none)
                    ForEach(PriorityTier.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)

                ForEach(entries) { entry in
                    NavigationLink {
                        EntryDetailView(entry: entry, services: services, onChange: reload)
                    } label: {
                        EntryRow(entry: entry)
                    }
                    .swipeActions(edge: .trailing) {
                        if entry.tier != .rarely {
                            Button("Push back", systemImage: "arrow.down.to.line") { change { try services.store.pushBack(entry) } }
                                .tint(.orange)
                        }
                    }
                    .swipeActions(edge: .leading) {
                        if entry.tier != .now {
                            Button("Bring forward", systemImage: "arrow.up.to.line") { change { try services.store.bringForward(entry) } }
                                .tint(.green)
                        }
                    }
                }
            }
            .overlay {
                if entries.isEmpty {
                    ContentUnavailableView(query.isEmpty ? "No words yet" : "No matches",
                                           systemImage: "character.book.closed",
                                           description: Text(query.isEmpty ? "Press your Translate Screen shortcut on any \(services.languages.learningName) text, then tap words to save them." : ""))
                }
            }
            .navigationTitle("To Learn (\(entries.count))")
            .searchable(text: $query, prompt: services.languages.language.searchPrompt)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { ReportButton(screen: "To Learn") }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("More", systemImage: "ellipsis.circle") {
                        Button("Reports", systemImage: "ladybug") { showReports = true }
                        Button("Languages", systemImage: "globe") { showLanguages = true }
                        Button("Setup", systemImage: "gearshape") { showSetup = true }
                        Button("About", systemImage: "info.circle") { showAbout = true }
                    }
                }
            }
            .sheet(isPresented: $showReports) { ReportsListView() }
            .sheet(isPresented: $showSetup) { SetupView(languages: services.languages, onDone: { showSetup = false }) }
            .sheet(isPresented: $showLanguages) { LanguagesView(languages: services.languages, onNativeChange: services.warmUp) }
            .sheet(isPresented: $showAbout) { AboutView(attribution: services.languages.language.dictionaryAttribution) }
        }
        .onAppear(perform: reload)
        .onChange(of: query) { reload() }
        .onChange(of: tier) { reload() }
    }

    private func change(_ action: () throws -> Void) {
        try? action()
        reload()
    }

    private func reload() {
        entries = (try? services.store.entries(tier: tier, matching: query)) ?? []
    }
}

private struct EntryRow: View {
    let entry: VocabEntry

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(entry.simplified).font(.title2)
                    Text(entry.readings.first?.pronunciation ?? "").foregroundStyle(.secondary)
                }
                Text(entry.readings.first?.definitions.first ?? "no definition")
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            TierBadge(tier: entry.tier)
        }
    }
}

struct TierBadge: View {
    let tier: PriorityTier

    var body: some View {
        Text(tier.title)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(tier.color.opacity(0.15), in: .capsule)
            .foregroundStyle(tier.color)
    }
}

extension PriorityTier {
    var title: String {
        switch self {
        case .now: "Now"
        case .later: "Later"
        case .rarely: "Rarely"
        }
    }

    var color: Color {
        switch self {
        case .now: .blue
        case .later: .orange
        case .rarely: .gray
        }
    }
}
