import LiteracyKit
import SwiftData
import SwiftUI
import UIKit

struct EntryDetailView: View {
    let entry: VocabEntry
    let services: AppServices
    let onChange: () -> Void
    @State private var confirmDelete = false
    @State private var talking = false
    /// The sighting the owner is asked about, and all sightings of this word with the same text.
    @State private var askedAboutSighting: (id: UUID, gone: Set<PersistentIdentifier>)?
    /// The user deleted these sightings here. The list hides them at once, and the store write ends later. Do not read their models
    /// again. Read only `persistentModelID`, which is safe on a deleted model.
    @State private var removedSightings: Set<PersistentIdentifier> = []
    @State private var report: WordReportDraft?
    /// Runs after this screen has gone, so no model is deleted or changed while the screen draws. It needs no delay and
    /// holds only its snapshot.
    @State private var afterLeaving: (@MainActor () -> Void)?
    /// The word's level as its list row has it. Nil from the practice sheet (it has no row) or if the word is not in the list.
    var level: Int?
    /// Loaded off the main actor before the detail shows, so nothing appears late and moves the content below it.
    @State private var characters: CharacterBreakdownView.Found?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if characters != nil { list } else { ProgressView() }
        }
        .navigationDestination(isPresented: $talking) { services.talkView(word: entry.text) { talking = false } }
        .task { characters = await CharacterBreakdownView.load(entry.text, services.languages.language) }
    }

    private var list: some View {
        List {
            Section {
                HStack {
                    Text(entry.text).font(.largeTitle).accessibilityIdentifier("detail-title")
                    Spacer()
                    SpeakButton(services: services, text: entry.text, id: "detail:\(entry.text)")
                    FamiliarityBadge(level: entry.familiarity)
                }
                Picker("Familiarity", selection: Binding(get: { entry.familiarity }, set: { level in
                    // The list shows the change at its next update.
                    try? services.store.setFamiliarity(level, for: entry)
                })) {
                    ForEach(Familiarity.allCases, id: \.self) { Text("\($0.rawValue)").tag($0) }
                }
                .pickerStyle(.segmented)
                NoVoiceNotice(services: services)
                Button("Talk about this word") { talking = true }
                    .accessibilityIdentifier("talk-about-\(entry.text)")
            }
            practiceSection
            Section {
                if entry.readings.isEmpty {
                    Text("no definition").foregroundStyle(.secondary)
                }
                if let label = services.languages.language.levelLabel(level) {
                    Text(label).font(.caption).foregroundStyle(.secondary).accessibilityIdentifier("detail-level")
                }
                ForEach(entry.readings, id: \.self) { reading in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(reading.pronunciation).font(.headline)
                        Text(reading.definitions.joined(separator: "; ")).foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Meanings")
            } footer: {
                if let note = services.languages.definitionsNote { Text(note) }
            }
            // It is in place on the first frame. The hook opens on a tap, so nothing below grows without a tap.
            Section("Characters") {
                CharacterBreakdownView(word: entry.text, services: services, preloaded: characters)
            }
            Section("Seen \(sightings.count)×") {
                ForEach(sightings) { occasion in
                    VStack(alignment: .leading, spacing: 6) {
                        if let crop = occasion.cropJPEG, let image = UIImage(data: crop) {
                            Image(uiImage: image).resizable().scaledToFit()
                                .frame(maxHeight: 120).clipShape(.rect(cornerRadius: 6))
                        }
                        HStack {
                            Text(occasion.text).fixedSize(horizontal: false, vertical: true)
                            Spacer()
                            SpeakButton(services: services, text: occasion.text, id: "sighting:\(occasion.id)", isPassage: true)
                        }
                        if let reading = occasion.reading {
                            Text(reading).font(.subheadline).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if let translation = occasion.translation {
                            Text(translation).font(.subheadline).accessibilityIdentifier("sighting-translation").fixedSize(horizontal: false, vertical: true)
                        }
                        if reporter != nil {
                            Button("Report a mistake", systemImage: "exclamationmark.bubble") {
                                report = draft(for: occasion)
                            }
                            .font(.subheadline).buttonStyle(.borderless)
                        }
                        Button("Delete sentence", systemImage: "trash", role: .destructive) {
                            askedAboutSighting = (occasion.id, Set(entry.occasions.filter { $0.text == occasion.text }
                                .map(\.persistentModelID)))
                        }
                        .font(.subheadline).buttonStyle(.borderless)
                        .accessibilityHint("Deletes this sentence, its translation and its picture; the word stays")
                        HStack {
                            Label(occasion.origin.title, systemImage: occasion.origin.symbol)
                            Text(occasion.capturedAt, format: .dateTime.day().month().year().hour().minute())
                            if occasion.translation != nil {
                                // All sentences of a list are translated into its native language.
                                Text(LanguageNames.englishShort(Locale.Language(identifier: entry.native)))
                            }
                        }
                        .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Section {
                Button("Delete word", systemImage: "trash", role: .destructive) { confirmDelete = true }
            }
        }
        .task { try? services.store.deriveMissingReadings(of: entry, language: services.languages.language) }
        .onDisappear {
            services.speaker.stop()
            let run = afterLeaving
            afterLeaving = nil
            run?()
        }
        .navigationTitle(entry.text)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $report) { draft in
            if let reporter {
                WordReportView(draft: draft, reporter: reporter) { checked, image in
                    file(checked, draft: draft, image: image, with: reporter)
                }
            }
        }
        .confirmDelete("Delete this sentence?", message: "Its reading, translation and picture go too. \(entry.text) stays in To Learn.",
                       item: $askedAboutSighting) {
            guard let asked = askedAboutSighting else { return }
            removedSightings.formUnion(asked.gone)
            let store = services.store, onChange = onChange
            Task {
                _ = try? await store.removeSighting(asked.id)
                onChange()
            }
        }
        .confirmationDialog("Delete \(entry.text) and everywhere it was seen?", isPresented: $confirmDelete,
                            titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                // Leave the screen first. SwiftData traps if this view reads a deleted model while it renders.
                let store = services.store, entry = entry, onChange = onChange, events = services.events
                afterLeaving = {
                    if (try? store.delete(entry)) != nil { events.record(UsageEvents.entryDeleted.name) }
                    onChange()
                }
                dismiss()
            }
        }
    }

    /// The word's sightings, newest first, without those deleted from this screen.
    private var sightings: [Occasion] {
        entry.occasions.filter { !removedSightings.contains($0.persistentModelID) }.sorted { $0.capturedAt > $1.capturedAt }
    }

    /// Practice: when the word is next due and the result of the last answers.
    @ViewBuilder private var practiceSection: some View {
        let answers = (try? services.store.lastAnswers(for: entry, limit: 5)) ?? []
        if entry.dueAt != nil || !answers.isEmpty {
            Section("Practice") {
                if let due = entry.dueAt {
                    LabeledContent("Next due") { Text(due, format: .dateTime.day().month().hour().minute()) }
                }
                ForEach(answers) { answer in
                    HStack {
                        Image(systemName: answer.correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(answer.correct ? .green : .red)
                            .accessibilityLabel(answer.correct ? "Right" : "Wrong")
                        Text(answer.kind.title)
                        Spacer()
                        Text(answer.answeredAt, format: .dateTime.day().month().hour().minute()).foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    /// Word reports, for words in the current learning language.
    private var reporter: WordReporter? {
        let language = services.languages.language
        guard language.id == entry.language else { return nil }
        return WordReporter(store: services.store, feedback: .group, language: language, native: entry.native)
    }

    private func draft(for occasion: Occasion) -> WordReportDraft {
        let pair = LanguagePair(learning: entry.language, native: Locale.Language(identifier: entry.native))
        return WordReportDraft(sighting: ReportSighting(occasion), opening: entry.text, source: .toLearn,
                               languagePairID: pair.telemetryID)
    }

    /// A reading or meaning report changes nothing, so it files in place. Other fixes can delete this word, so go from
    /// the screen first, as Delete does.
    private func file(_ checked: WordReport, draft: WordReportDraft, image: ReportImage?, with reporter: WordReporter) {
        let file: @MainActor () async -> Void = {
            _ = await reporter.fileInApp(checked, occasion: draft.occasion, image: image, languagePairID: draft.languagePairID)
            onChange()
        }
        guard checked.mistake != .meaning else {
            Task { await file() }
            return
        }
        afterLeaving = { Task { await file() } }
        dismiss()
    }
}
