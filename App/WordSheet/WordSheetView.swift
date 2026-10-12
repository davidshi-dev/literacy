import LiteracyKit
import SwiftUI

/// The tapped passage broken into words, all already in To Learn. Fix bad splits with merge
/// (join with next) and split (into characters); the passage's sightings move with them. Swipe a
/// word to report it as wrongly read (008-recognition-quality US3).
struct WordSheetView: View {
    @State private var model: WordSheetModel
    private let languages: LanguageSettings
    private let services: AppServices
    private let reports: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var report: WordReportDraft?

    init(passage: Passage, capture: CaptureSession, services: AppServices, translatedView: ReportImage?,
         reports: Bool = true) {
        _model = State(initialValue: WordSheetModel(passage: passage, capture: capture, services: services,
                                                    translatedView: translatedView))
        languages = services.languages
        self.services = services
        self.reports = reports
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Text(model.passage.text).font(.title3).fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        SpeakButton(services: services, text: model.passage.text, id: "passage")
                    }
                    if let translation = model.passage.translation {
                        Text(translation).foregroundStyle(.secondary)
                    }
                }
                Section {
                    if model.tokens.isEmpty {
                        Text("No \(languages.learningName) words in this text").foregroundStyle(.secondary)
                    }
                    ForEach(Array(model.tokens.enumerated()), id: \.offset) { index, token in
                        WordRow(token: token, count: model.counts[token.text], services: services)
                            .swipeActions(edge: .trailing) {
                                if reports {
                                    Button("Report", systemImage: "exclamationmark.bubble") {
                                        report = model.reportDraft(for: token)
                                    }
                                    .tint(.red)
                                }
                                // Visible but disabled, with the reason, until collection finishes (FR-055).
                                if token.text.count > 1 {
                                    Button(model.canCorrect ? "Split" : "Split (still collecting)") { model.split(at: index) }
                                        .tint(.orange).disabled(!model.canCorrect)
                                }
                                if index < model.tokens.count - 1 {
                                    Button(model.canCorrect ? "Merge ↓" : "Merge (still collecting)") { model.merge(at: index) }
                                        .tint(.indigo).disabled(!model.canCorrect)
                                }
                            }
                    }
                } header: {
                    Text("Words")
                } footer: {
                    if let note = languages.definitionsNote { Text(note) }
                }
                NoVoiceNotice(services: services)
                if let error = model.error {
                    Text(error).foregroundStyle(.red)
                }
            }
            .onDisappear { services.speaker.stop() }
            .onChange(of: model.canCorrect) { model.refresh() }
            .sheet(item: $report) { draft in
                WordReportView(draft: draft, reporter: model.reporter) { checked, image in
                    Task { await model.file(checked, occasion: draft.occasion, image: image) }
                }
            }
            .navigationTitle("Words")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

private struct WordRow: View {
    let token: WordToken
    /// Sightings in To Learn; nil when the word was not collected.
    let count: Int?
    let services: AppServices

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(token.text).font(.title2)
                    Text(token.readings.first?.pronunciation ?? "").foregroundStyle(.secondary)
                }
                Text(token.readings.first?.definitions.first ?? "no definition")
                    .font(.subheadline)
                    .foregroundStyle(token.readings.isEmpty ? .tertiary : .secondary)
                    .lineLimit(2)
            }
            Spacer()
            SpeakButton(services: services, text: token.text, id: "word:\(token.text)")
            switch count {
            case 1?:
                Text("new").font(.caption.weight(.medium)).foregroundStyle(.green)
            case let seen?:
                Text("seen \(seen)×").font(.caption).foregroundStyle(.secondary)
            case nil:
                EmptyView()
            }
        }
    }
}
