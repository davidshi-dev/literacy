import LiteracyKit
import SwiftData
import SwiftUI
import UIKit

/// Draws one `PracticeSession`: the card, its feedback, "I know this" with undo, and the summary at the end.
/// The session decides everything. This view only draws it and forwards taps.
struct PracticeSessionView: View {
    let session: PracticeSession
    let services: AppServices
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            switch session.state {
            case .loading:
                ProgressView().frame(maxHeight: .infinity)
            case .nothingToPractise:
                ContentUnavailableView("Nothing to practise", systemImage: "checkmark.circle",
                                       description: Text("Every word is fully familiar or has no card to ask."))
                    .frame(maxHeight: .infinity)
            case .asking:
                if let card = session.card {
                    CardScreen(session: session, answers: CardAnswers(session), card: card, services: services)
                        .id(card.id)
                } else if let part = session.partCard {
                    PartCardScreen(session: session, answers: CardAnswers(session), part: part).id(part.part)
                }
            case .finished:
                PracticeSummaryView(summary: session.summary, onDone: onClose)
            }
            if session.canUndoKnown { undoBar }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Leave") {
                    session.leave()
                    onClose()
                }
                .accessibilityIdentifier("practice-leave")
            }
            ToolbarItem(placement: .principal) {
                if session.state == .asking {
                    Text("Card \(session.asked) of \(session.planned)").font(.footnote).foregroundStyle(.secondary)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if session.state == .asking, session.card != nil, session.result == nil {
                    Button("I know this", systemImage: "checkmark.seal") { Task { await session.knowThis() } }
                        .accessibilityIdentifier("practice-know")
                }
            }
        }
        .navigationBarBackButtonHidden()
        .onDisappear { services.speaker.stop() }
    }

    private var undoBar: some View {
        HStack {
            Text("Marked as known").foregroundStyle(.secondary)
            Spacer()
            Button("Undo") { Task { await session.undoKnown() } }
                .accessibilityIdentifier("practice-undo")
        }
        .padding()
        .background(.bar)
    }
}

/// Where a card's answers go: directly to the session (word practice), or through an alarm challenge, which counts them.
struct CardAnswers {
    let submit: (String) async -> Void
    let gap: (String) async -> Void
    let dontKnow: () async -> Void
    let choose: (String) async -> Void
    let choosePart: (String) async -> Void
    let advance: () async -> Void

    init(_ session: PracticeSession) {
        submit = { await session.submit(reading: $0) }
        gap = { await session.submit(gap: $0) }
        dontKnow = { await session.dontKnow() }
        choose = { await session.choose($0) }
        choosePart = { await session.choose(part: $0) }
        advance = { await session.advance() }
    }

    init(_ challenge: AlarmChallenge) {
        submit = { await challenge.submit(reading: $0) }
        gap = { await challenge.submit(gap: $0) }
        dontKnow = { await challenge.dontKnow() }
        choose = { await challenge.choose($0) }
        choosePart = { await challenge.choose(part: $0) }
        advance = { await challenge.advance() }
    }
}

/// A part card (022 Story 3): the part, and meanings to choose from. A right answer moves on by itself, a wrong one waits on Continue.
struct PartCardScreen: View {
    let session: PracticeSession
    let answers: CardAnswers
    let part: PartCard

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(part.part).font(.system(size: 56)).frame(maxWidth: .infinity)
                    .accessibilityIdentifier("practice-part")
                ChoiceButtons(choices: part.choices, right: part.rightChoice, answered: session.result != nil,
                              identifier: { $0 == part.rightChoice ? "practice-part-right" : "practice-part-wrong" }) { meaning in
                    await answers.choosePart(meaning)
                }
                if let result = session.result {
                    Divider()
                    ResultLabel(correct: result.correct)
                    if !result.correct { ContinueButton { await answers.advance() } }
                }
            }
            .padding()
        }
        .autoAdvance(after: session.result, advance: answers.advance)
    }
}

/// The meanings to choose from. After an answer the right one is green and the rest grey.
struct ChoiceButtons: View {
    let choices: [String]
    let right: String
    let answered: Bool
    let identifier: (String) -> String?
    let choose: (String) async -> Void

    var body: some View {
        ForEach(choices, id: \.self) { meaning in
            Button { Task { await choose(meaning) } } label: {
                Text(meaning).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
            }
            .buttonStyle(.bordered)
            .tint(!answered ? .accentColor : meaning == right ? .green : .gray)
            .disabled(answered)
            .modifier(OptionalIdentifier(id: identifier(meaning)))
        }
    }
}

/// Sets an identifier only when one is given.
private struct OptionalIdentifier: ViewModifier {
    let id: String?
    @ViewBuilder func body(content: Content) -> some View {
        if let id { content.accessibilityIdentifier(id) } else { content }
    }
}

struct ResultLabel: View {
    let correct: Bool
    var body: some View {
        Label(correct ? "Right" : "Not quite", systemImage: correct ? "checkmark.circle.fill" : "xmark.circle.fill")
            .font(.headline).foregroundStyle(correct ? .green : .red)
            .accessibilityIdentifier("practice-result")
    }
}

struct ContinueButton: View {
    let advance: () async -> Void
    var body: some View {
        Button("Continue") { Task { await advance() } }
            .buttonStyle(.borderedProminent).controlSize(.large).frame(maxWidth: .infinity)
            .accessibilityIdentifier("practice-continue")
    }
}

private extension View {
    /// A right answer goes to the next card after 700 ms. A wrong one waits, so the owner can read the answer.
    func autoAdvance(after result: PracticeSession.Result?, advance: @escaping () async -> Void) -> some View {
        task(id: result) {
            guard result?.correct == true else { return }
            try? await Task.sleep(for: .milliseconds(700))
            if !Task.isCancelled { await advance() }
        }
    }
}

/// One card and what follows its answer. Word practice and the alarm challenge both draw it.
struct CardScreen: View {
    let session: PracticeSession
    let answers: CardAnswers
    let card: Card
    let services: AppServices
    @State private var typed = ""
    @State private var detail: VocabEntry?
    @State private var detailLevel: Int?
    /// The sentence the last Hint tap gave, and whether a tap would give one (nil until asked).
    @State private var hint: String?
    @State private var hintAvailable: Bool?
    /// A write or choose card gives one hint, even if the sentence is hidden or deleted afterwards.
    @State private var hintUsed = false
    /// The sentence the owner is asked to delete (the card's own or the hint's).
    @State private var askedAboutDelete: Bool?
    /// The sentence the owner is asked to hide (true: the hint's, false: the card's own).
    @State private var askedAboutHide: Bool?
    /// The sentence being reported, and the card it was on.
    @State private var report: WordReportDraft?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                switch card.kind {
                case .read: read
                case .writeReading: write
                case .chooseMeaning: choose
                case .writeSentence, .writeSentenceReading, .translate: SentenceCard(session: session, card: card, services: services)
                case .fillGap: fillGap
                }
                if let result = session.result { feedback(result) }
            }
            .padding()
        }
        // A right answer goes to the next card automatically. A wrong answer waits, so the owner can read the answer.
        .task(id: card.id) { hintUsed = false; hintAvailable = await session.hintAvailable(for: card) }
        .confirmDelete("Delete this sentence?", message: "Its reading, translation and picture go too. \(card.word.text) stays in To Learn.",
                       item: $askedAboutDelete) {
            let hinted = askedAboutDelete == true
            Task {
                if hinted { await session.deleteHint(for: card) } else { await session.deleteSentence(of: card) }
                hint = nil
                hintAvailable = await session.hintAvailable(for: card)
            }
        }
        .confirmDelete("Hide this sentence?", message: "It won't be shown again on a card or as a hint on this phone. Nothing is sent.",
                       confirm: "Hide", item: $askedAboutHide) {
            let hinted = askedAboutHide == true
            Task {
                await session.hideSentence(of: card, hinted: hinted)
                hint = nil
                hintAvailable = await session.hintAvailable(for: card)
            }
        }
        .sheet(item: $report) { draft in
            WordReportView(draft: draft, reporter: wordReporter) { checked, image in
                Task { await fileReport(checked, draft: draft, image: image) }
            }
        }
        .autoAdvance(after: session.result, advance: answers.advance)
        .sheet(item: $detail) { entry in
            NavigationStack {
                EntryDetailView(entry: entry, services: services, onChange: {}, level: detailLevel)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { detail = nil } } }
            }
        }
    }

    // MARK: Read

    @ViewBuilder private var read: some View {
        if let passage = card.passage {
            if hint == nil || session.isRevealed, let crop = passage.cropJPEG, let image = UIImage(data: crop) {
                Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 160).clipShape(.rect(cornerRadius: 8))
                    .accessibilityHidden(true)
            }
        }
        // A hint replaces the sentence until the answer shows. Then the card's own sentence shows with its translation.
        if let sentence = session.isRevealed ? card.passage?.text : hint ?? card.passage?.text {
            Text(highlighted(sentence, word: card.word.text)).font(.title3)
                .accessibilityIdentifier("practice-sentence")
            deleteSentenceControl
        } else {
            Text(card.word.text).font(.system(size: 56))
        }
        if session.isRevealed {
            revealed
            GradeButtons(session: session)
        } else {
            Button("Show answer") { session.reveal() }
                .buttonStyle(.borderedProminent).controlSize(.large).frame(maxWidth: .infinity)
                .accessibilityIdentifier("practice-reveal")
            hintControl
        }
    }

    private var revealed: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button { open() } label: { Text(card.word.text).font(.largeTitle) }
                    .accessibilityIdentifier("practice-word")
                SpeakButton(services: services, text: card.word.text, id: "practice:\(card.word.text)")
            }
            NoVoiceNotice(services: services)
            ForEach(card.readings, id: \.self) { reading in
                VStack(alignment: .leading, spacing: 2) {
                    Text(reading.pronunciation).font(.headline)
                        .accessibilityIdentifier("practice-reading")
                    Text(reading.definitions.joined(separator: "; ")).foregroundStyle(.secondary)
                }
            }
            if let translation = session.sentenceTranslation {
                Text(translation).font(.subheadline).padding(.top, 4)
                    .accessibilityIdentifier("practice-translation")
            }
        }
    }

    private func open() {
        guard let id = card.word.entryID else { return }
        Task {
            detailLevel = await session.currentLevel()
            detail = try? services.store.entries(withIDs: [id]).first
        }
    }

    private func highlighted(_ text: String, word: String) -> AttributedString {
        var attributed = AttributedString(text)
        if let range = attributed.range(of: word) {
            attributed[range].backgroundColor = .yellow.opacity(0.45)
            attributed[range].font = .title3.bold()
        }
        return attributed
    }

    // MARK: Write

    @ViewBuilder private var write: some View {
        Text(card.word.text).font(.system(size: 56)).frame(maxWidth: .infinity)
        hintSentence
        if session.result == nil {
            AnswerField(prompt: "Type its reading", id: "practice-reading-field", text: $typed, submit: submit)
            HStack {
                Button("Don't know") { Task { await answers.dontKnow() } }
                    .buttonStyle(.bordered).accessibilityIdentifier("practice-dont-know")
                Button("Check", action: submit)
                    .buttonStyle(.borderedProminent).accessibilityIdentifier("practice-check")
                    .disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .controlSize(.large).frame(maxWidth: .infinity)
            hintControl
        }
    }

    private func submit() {
        guard !typed.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        Task { await answers.submit(typed) }
    }

    // MARK: Fill the gap

    /// A good sentence with the word blanked out. The user types the word. The answer is right or wrong at once. The card has no Hint.
    @ViewBuilder private var fillGap: some View {
        if let sentence = card.sentence?.joined(blank: "＿＿＿") {
            Text("Which word fits the gap?").foregroundStyle(.secondary)
            if case .gap(_, let translation) = card.sentence {
                Text(translation).font(.subheadline).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("practice-gap-translation")
            }
            Text(sentence).font(.title3).fixedSize(horizontal: false, vertical: true).accessibilityLabel(sentence.replacingOccurrences(of: "＿＿＿", with: "blank"))
                .accessibilityIdentifier("practice-gap-sentence")
            if session.result == nil {
                AnswerField(prompt: "Type the word", id: "practice-gap-field", text: $typed, submit: submitGap)
                Button("Check", action: submitGap)
                    .buttonStyle(.borderedProminent).controlSize(.large).frame(maxWidth: .infinity)
                    .disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityHint(typed.isEmpty ? "Type the word first" : "Checks the word")
                    .accessibilityIdentifier("practice-check")
            }
        }
    }

    private func submitGap() {
        guard !typed.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        Task { await answers.gap(typed) }
    }

    // MARK: Choose

    @ViewBuilder private var choose: some View {
        Text(card.word.text).font(.system(size: 56)).frame(maxWidth: .infinity)
        hintSentence
        ChoiceButtons(choices: card.choices, right: card.rightChoice ?? "", answered: session.result != nil, identifier: { _ in nil }) {
            await answers.choose($0)
        }
        if session.result == nil { hintControl }
    }

    // MARK: Hint

    /// The hint on a write or choose card: the sentence, highlighted, with no reading or translation.
    @ViewBuilder private var hintSentence: some View {
        if let hint {
            Text(highlighted(hint, word: card.word.text)).font(.title3)
                .accessibilityIdentifier("practice-hint-sentence")
            deleteSentenceControl
        }
    }

    /// Deletes the sentence on screen if it is from the owner's captures (never a library sentence).
    @ViewBuilder private var deleteSentenceControl: some View {
        let hinted = hint != nil && !session.isRevealed
        if session.canHide(for: card, hinted: hinted) {
            Button { askedAboutHide = hinted } label: {
                Label("Hide sentence", systemImage: "eye.slash")
            }
                .font(.subheadline).buttonStyle(.borderless).labelStyle(MinTapTargetLabelStyle())
                .accessibilityLabel("Hide this sentence")
                .accessibilityHint("Never shows this sentence again on a card or as a hint")
                .accessibilityIdentifier("practice-hide-sentence")
        }
        if hinted ? session.hintIsDeletable(for: card) : card.passage?.sightingID != nil {
            HStack(spacing: 24) {
                Button("Report", systemImage: "exclamationmark.bubble") { Task { await openReport(hinted: hinted) } }
                    .accessibilityHint("Reports words of this sentence that were read or split wrongly")
                    .accessibilityIdentifier("practice-report-sentence")
                Button("Delete sentence", systemImage: "trash", role: .destructive) { askedAboutDelete = hinted }
                    .accessibilityHint("Deletes this sentence, its translation and its picture; the word stays")
                    .accessibilityIdentifier("practice-delete-sentence")
            }
            .font(.subheadline).buttonStyle(.borderless)
            .labelStyle(MinTapTargetLabelStyle())
        }
    }

    /// Opens the report sheet for the sentence on screen, with the card's word picked.
    private func openReport(hinted: Bool) async {
        guard let sighting = hinted ? await session.reportSource(forHintOf: card) : await session.reportSource(for: card) else { return }
        report = WordReportDraft(sighting: sighting, opening: card.word.text, source: .practice,
                                 languagePairID: services.languages.pairID)
    }

    private var wordReporter: WordReporter {
        WordReporter(store: services.store, feedback: .group, language: services.languages.language,
                     native: services.languages.native.minimalIdentifier)
    }

    /// Files the report. If the report removed or changed the sentence, the card gets a new sentence, as after a delete.
    private func fileReport(_ checked: WordReport, draft: WordReportDraft, image: ReportImage?) async {
        guard await wordReporter.fileInApp(checked, occasion: draft.occasion, image: image, languagePairID: draft.languagePairID) else { return }
        if checked.mistake != .meaning, let id = draft.occasion {
            await session.sentenceReported(id, on: card)
            hint = nil
            hintAvailable = await session.hintAvailable(for: card)
        }
    }

    /// Hint on every kind of card. A write or choose card gives one hint. A read card gives a different sentence each tap.
    /// It is disabled, with the reason beside it, if the word has no sentence to show.
    private var hintControl: some View {
        VStack(spacing: 4) {
            Button("Hint", systemImage: "lightbulb") { Task { hint = await session.hint(for: card); hintUsed = hint != nil } }
                .buttonStyle(.bordered).labelStyle(MinTapTargetLabelStyle())
                .disabled(hintAvailable != true || (card.kind != .read && hintUsed))
                .accessibilityHint("Shows an example sentence that holds the word")
                .accessibilityIdentifier("practice-hint")
            if hintAvailable == false {
                Text("No example sentence for this word.").font(.footnote).foregroundStyle(.secondary)
                    .accessibilityIdentifier("practice-hint-unavailable")
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Feedback

    @ViewBuilder private func feedback(_ result: PracticeSession.Result) -> some View {
        Divider()
        ResultLabel(correct: result.correct)
        if card.kind == .writeReading, let right = result.right {
            Text(marked(right, wrong: Set(result.wrongSyllables))).font(.title2)
                .accessibilityIdentifier("practice-right-reading")
            ForEach(card.readings, id: \.self) {
                Text($0.definitions.joined(separator: "; ")).foregroundStyle(.secondary)
                    .accessibilityIdentifier("practice-definitions")
            }
        } else if card.kind == .fillGap, let right = result.right {
            Text(right).font(.title2).accessibilityIdentifier("practice-right-word")
        } else if card.kind == .chooseMeaning, let right = result.right {
            if let reading = result.reading {
                Text(reading).font(.title2).accessibilityIdentifier("practice-right-reading")
            }
            Text(right).foregroundStyle(.secondary)
        }
        if !result.correct {
            // Continue first: the breakdown and its hook fill in below it and never move it.
            ContinueButton { await answers.advance() }
            CharacterBreakdownView(word: card.word.text, services: services)
        }
    }

    /// The right reading. The syllables that were typed wrong are red.
    private func marked(_ reading: String, wrong: Set<Int>) -> AttributedString {
        var output = AttributedString()
        for (index, syllable) in reading.split(separator: " ").enumerated() {
            var piece = AttributedString(index == 0 ? String(syllable) : " " + syllable)
            if wrong.contains(index) { piece.foregroundColor = .red }
            output += piece
        }
        return output
    }
}

/// The typed-answer field of a Write and a Fill-the-gap card. It has many lines so it grows at large text sizes (a single-line
/// field clips). `onChange` catches Return and submits.
private struct AnswerField: View {
    let prompt: LocalizedStringKey
    let id: String
    @Binding var text: String
    let submit: () -> Void

    var body: some View {
        TextField(prompt, text: $text, axis: .vertical)
            .lineLimit(1...3)
            .onChange(of: text) {
                guard text.contains(where: \.isNewline) else { return }
                text.removeAll(where: \.isNewline)
                submit()
            }
            .textFieldStyle(.roundedBorder).font(.title2)
            .textInputAutocapitalization(.never).autocorrectionDisabled()
            .submitLabel(.done)
            .accessibilityIdentifier(id)
    }
}

/// A label whose tappable area is at least 44 x 44 pt, as the hit-region audit requires.
private struct MinTapTargetLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        Label(configuration).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
    }
}
