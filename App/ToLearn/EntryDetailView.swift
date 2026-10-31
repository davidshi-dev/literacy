import LiteracyKit
import SwiftUI
import UIKit

struct EntryDetailView: View {
    let entry: VocabEntry
    let services: AppServices
    let onChange: () -> Void
    @State private var confirmDelete = false
    @State private var report: WordReportDraft?
    /// Runs once this screen has left, so no model is deleted or rewritten while it is still drawing. It needs no delay and holds only what it snapshotted.
    @State private var afterLeaving: (@MainActor () -> Void)?
    /// The word's level label, looked up off the main actor when the screen appears.
    @State private var levelLabel: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                HStack {
                    Text(entry.text).font(.largeTitle)
                    Spacer()
                    SpeakButton(services: services, text: entry.text, id: "detail:\(entry.text)")
                    FamiliarityBadge(level: entry.familiarity)
                }
                Picker("Familiarity", selection: Binding(get: { entry.familiarity }, set: { level in
                    // The list shows the change when it is next applied.
                    try? services.store.setFamiliarity(level, for: entry)
                })) {
                    ForEach(Familiarity.allCases, id: \.self) { Text("\($0.rawValue)").tag($0) }
                }
                .pickerStyle(.segmented)
                NoVoiceNotice(services: services)
            }
            practiceSection
            Section {
                if entry.readings.isEmpty {
                    Text("no definition").foregroundStyle(.secondary)
                }
                ForEach(entry.readings, id: \.self) { reading in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(reading.pronunciation).font(.headline)
                            if let levelLabel {
                                Text(levelLabel).font(.caption).foregroundStyle(.secondary).accessibilityIdentifier("detail-level")
                            }
                        }
                        Text(reading.definitions.joined(separator: "; ")).foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Meanings")
            } footer: {
                if let note = services.languages.definitionsNote { Text(note) }
            }
            Section("Seen \(entry.sightingCount)×") {
                ForEach(entry.occasions.sorted { $0.capturedAt > $1.capturedAt }) { occasion in
                    VStack(alignment: .leading, spacing: 6) {
                        if let crop = occasion.cropJPEG, let image = UIImage(data: crop) {
                            Image(uiImage: image).resizable().scaledToFit()
                                .frame(maxHeight: 120).clipShape(.rect(cornerRadius: 6))
                        }
                        HStack {
                            Text(occasion.text).fixedSize(horizontal: false, vertical: true)
                            Spacer()
                            SpeakButton(services: services, text: occasion.text, id: "sighting:\(occasion.id)")
                        }
                        if let reading = occasion.reading {
                            Text(reading).font(.subheadline).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if let translation = occasion.translation {
                            Text(translation).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                        }
                        if let reporter {
                            Button("Report a mistake", systemImage: "exclamationmark.bubble") {
                                report = draft(for: occasion)
                            }
                            .font(.subheadline).buttonStyle(.borderless)
                        }
                        HStack {
                            Label(occasion.origin.title, systemImage: occasion.origin.symbol)
                            Text(occasion.capturedAt, format: .dateTime.day().month().year().hour().minute())
                            if occasion.translation != nil {
                                // A list's sentences are all translated into its native language.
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
        .task {
            let language = services.languages.language
            let text = entry.text
            let level = await Task.detached { language.levels(of: [text])[text] }.value
            levelLabel = language.levelLabel(level)
        }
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
        .confirmationDialog("Delete \(entry.text) and everywhere it was seen?", isPresented: $confirmDelete,
                            titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                // Leave the screen first: reading a deleted model while this view is still
                // rendering traps in SwiftData.
                let store = services.store, entry = entry, onChange = onChange
                afterLeaving = {
                    try? store.delete(entry)
                    onChange()
                }
                dismiss()
            }
        }
    }

    /// Practice: when the word is next due and how the last answers went (011-word-practice Story 8).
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
        return WordReporter(store: services.store, feedback: .app, language: language, native: entry.native)
    }

    /// The sighting as captured: its words in the order they appear in the passage. A keyboard
    /// sighting has no image, so only reading/meaning can be reported.
    private func draft(for occasion: Occasion) -> WordReportDraft {
        let text = occasion.text
        let split = occasion.entries.map(\.text).sorted {
            (text.range(of: $0)?.lowerBound ?? text.endIndex) < (text.range(of: $1)?.lowerBound ?? text.endIndex)
        }
        return WordReportDraft(word: entry.text, passageText: text, split: split,
                               occasion: occasion.origin == .keyboard ? nil : occasion.id,
                               image: occasion.cropJPEG.map(ReportImage.encoded), numbers: nil, source: .toLearn,
                               languagePairID: "\(entry.language)>\(entry.native)")
    }

    /// Reading/meaning changes nothing, so it files in place. Any other fix may delete this word, so
    /// leave the screen first, as Delete does.
    private func file(_ checked: WordReport, draft: WordReportDraft, image: ReportImage?, with reporter: WordReporter) {
        let file: @MainActor () async -> Void = {
            do {
                try await reporter.file(checked, occasion: draft.occasion, image: image, appVersion: AppVersion.current,
                                        telemetry: await TelemetryWriter.app.recent(10))
                AppServices.shared.reportChanged()
            } catch {
                TelemetryWriter.app.record(TelemetryErrorEntry(stage: "wordReport", error: error,
                                                               languagePairID: draft.languagePairID,
                                                               appVersion: AppVersion.current))
            }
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
