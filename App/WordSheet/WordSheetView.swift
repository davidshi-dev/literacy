import LiteracyKit
import SwiftUI

/// The tapped passage as words, all already in To Learn. Merge (join with next) and split (into characters) fix bad
/// splits, and the passage's sightings move with them. Swipe a word to report it as wrongly read.
struct WordSheetView: View {
    @State private var model: WordSheetModel
    private let languages: LanguageSettings
    private let services: AppServices
    private let reports: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var report: WordReportDraft?
    @State private var confirmDelete = false
    @State private var talk: TalkAbout?
    /// The conversation about a word, built by the app. Nil in the share extension, which has no microphone flow.
    private let talkView: TalkViewBuilder?

    init(passage: Passage, capture: CaptureSession, services: AppServices, translatedView: ReportImage?,
         reports: Bool = true, talkView: TalkViewBuilder? = nil) {
        self.talkView = talkView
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
                        SpeakButton(services: services, text: model.passage.text, id: "passage", isPassage: true)
                    }
                    if let translation = model.passage.translation {
                        Text(translation).foregroundStyle(.secondary)
                    }
                    NoVoiceNotice(services: services)
                    // Visible but disabled, with the reason, until collection finishes. It sits beside the passage,
                    // so it shows without scrolling in the half-height sheet.
                    Button(model.canCorrect ? "Delete passage" : "Delete passage (still collecting)", systemImage: "trash",
                           role: .destructive) { confirmDelete = true }
                        .disabled(!model.canCorrect)
                }
                Section {
                    if model.tokens.isEmpty {
                        Text("No \(languages.learningName) words in this text").foregroundStyle(.secondary)
                    }
                    ForEach(Array(model.tokens.enumerated()), id: \.offset) { index, token in
                        Group {
                        WordRow(token: token, count: model.counts[token.text], services: services)
                            .swipeActions(edge: .trailing) {
                                if reports {
                                    Button("Report", systemImage: "exclamationmark.bubble") {
                                        report = model.reportDraft(for: token)
                                    }
                                    .tint(.red)
                                }
                                // Visible but disabled, with the reason, until collection finishes.
                                if token.text.count > 1 {
                                    Button(model.canCorrect ? "Split" : "Split (still collecting)") { model.split(at: index) }
                                        .tint(.orange).disabled(!model.canCorrect)
                                }
                                if index < model.tokens.count - 1 {
                                    Button(model.canCorrect ? "Merge ↓" : "Merge (still collecting)") { model.merge(at: index) }
                                        .tint(.indigo).disabled(!model.canCorrect)
                                }
                            }
                        if talkView != nil, model.counts[token.text] != nil {   // only a word collected into To Learn
                            Button("Talk about this word", systemImage: "bubble.left.and.bubble.right") {
                                talk = TalkAbout(word: token.text)
                            }
                            .accessibilityIdentifier("talk-about-\(token.text)")
                        }
                        // Its own row, so the word's row stays one line tall: its swipe actions and speaker sit on that line.
                        CharacterBreakdownView(word: token.text, services: services)
                        }
                    }
                } header: {
                    Text("Words")
                } footer: {
                    if let note = languages.definitionsNote { Text(note) }
                }
                if let error = model.error {
                    Text(error).foregroundStyle(.red)
                }
            }
            .onAppear { services.events.record(UsageEvents.wordSheetOpened.name) }
            .onDisappear { services.speaker.stop() }
            .onChange(of: model.canCorrect) { model.refresh() }
            .navigationDestination(item: $talk) { talk in
                talkView?(talk.word) { self.talk = nil }
            }
            .sheet(item: $report) { draft in
                WordReportView(draft: draft, reporter: model.reporter) { checked, image in
                    Task { await model.file(checked, occasion: draft.occasion, image: image) }
                }
            }
            .confirmDelete("Delete this passage?",
                           message: "Its box leaves the picture and its sentences leave every word they gave. The words stay in To Learn.",
                           isPresented: $confirmDelete) {
                model.remove()
                dismiss()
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

typealias TalkViewBuilder = (_ word: String, _ close: @escaping () -> Void) -> AnyView

private struct TalkAbout: Identifiable, Hashable { let word: String; var id: String { word } }
