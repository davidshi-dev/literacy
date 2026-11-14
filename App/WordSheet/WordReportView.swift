import LiteracyKit
import SwiftUI
import UIKit

/// What a word report starts from: the sentence's words, the one it was opened from, the sentence as captured,
/// and what goes with it.
struct WordReportDraft: Identifiable {
    let id = UUID()
    /// The word the report was opened from; it starts picked.
    let opening: String
    let passageText: String
    let split: [String]
    /// The sighting; nil for one without a screen image (keyboard), which allows only meaning.
    let occasion: UUID?
    /// The capture's original screen or the sighting's crop.
    let image: ReportImage?
    let numbers: PassageRecord?
    let source: WordReport.Source
    let languagePairID: String

    /// The sentence's words in passage order, each once: the chips.
    var words: [String] { PassageOrder.words(split, in: passageText) }
}

extension WordReportDraft {
    /// A stored sighting; a keyboard or word-of-the-hour one has no screen image, so only reading/meaning can be reported.
    init(sighting: ReportSighting, opening: String, source: WordReport.Source, languagePairID: String) {
        self.init(opening: opening, passageText: sighting.text, split: sighting.words,
                  occasion: [.keyboard, .wordOfTheHour].contains(sighting.origin) ? nil : sighting.id,
                  image: sighting.cropJPEG.map(ReportImage.encoded), numbers: nil, source: source, languagePairID: languagePairID)
    }
}

/// Report a wrongly read or split word. Not text is the default, so a picture read
/// as text takes one tap more than opening the form. `onSave` receives the checked report
/// and the image to attach; the caller files it with `WordReporter`.
struct WordReportView: View {
    let draft: WordReportDraft
    let reporter: WordReporter
    let onSave: (WordReport, ReportImage?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var mistake: WordReport.Mistake
    @State private var correctedText: String
    @State private var correctedSplit: String
    @State private var note = ""
    @State private var attach = true
    @State private var picked: Set<String>
    @State private var error: String?

    init(draft: WordReportDraft, reporter: WordReporter, onSave: @escaping (WordReport, ReportImage?) -> Void) {
        self.draft = draft
        self.reporter = reporter
        self.onSave = onSave
        _picked = State(initialValue: [draft.opening])
        _mistake = State(initialValue: draft.occasion == nil ? .meaning : .notText)
        _correctedText = State(initialValue: draft.passageText)
        _correctedSplit = State(initialValue: draft.split.joined(separator: " "))
    }

    private var mistakes: [WordReport.Mistake] {
        draft.occasion == nil ? [.meaning] : WordReport.Mistake.allCases
    }

    var body: some View {
        NavigationStack {
            Form {
                if let image = draft.image?.uiImage {
                    Section {
                        Toggle(draft.source == .capture ? "Attach this screen" : "Attach this crop", isOn: $attach)
                        if attach {
                            Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 220)
                        }
                    } footer: {
                        Text("It's used to check this mistake doesn't come back. It stays on this iPhone until the report is delivered, then it's deleted here.")
                    }
                }
                Section {
                    Text(draft.passageText).foregroundStyle(.secondary)
                    FlowLayout(spacing: 8) {
                        ForEach(draft.words, id: \.self) { word in chip(word) }
                    }
                } header: {
                    Text("Which words are wrong?")
                } footer: {
                    if picked.isEmpty {
                        Text("Pick at least one word").foregroundStyle(.red)
                    } else if picked.count >= WordReport.maxPickedWords {
                        Text("You can pick up to \(WordReport.maxPickedWords) words.")
                    }
                }
                Picker("What's wrong?", selection: $mistake) {
                    ForEach(mistakes, id: \.self) { Text(Self.label($0)).tag($0) }
                }
                .pickerStyle(.inline)
                switch mistake {
                case .misread:
                    Section("Correct text") { TextField("Correct text", text: $correctedText, axis: .vertical) }
                case .split:
                    Section {
                        TextField("Words", text: $correctedSplit, axis: .vertical)
                    } header: {
                        Text("Correct words")
                    } footer: {
                        Text("Separate words with spaces. Keep the same characters.")
                    }
                case .notText, .meaning:
                    EmptyView()
                }
                Section(mistake == .meaning ? "What's wrong with it?" : "Note") {
                    LimitedTextField(title: "Optional", text: $note, lines: 1...4, idPrefix: "note")
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle("Report word")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(picked.isEmpty) }
            }
        }
    }

    /// A word toggles on and off; one that would take the report over the server's caps can't be added.
    private func chip(_ word: String) -> some View {
        let on = picked.contains(word)
        let allowed = on || WordReport.canPick(word, among: Array(picked))
        return Button {
            if on { picked.remove(word) } else { picked.insert(word) }
        } label: {
            Text(word).font(.title3).padding(.horizontal, 12).padding(.vertical, 6)
                .background(on ? Color.accentColor : Color(.secondarySystemFill), in: Capsule())
                .foregroundStyle(on ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
        .disabled(!allowed)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(allowed ? "Picks or unpicks this word" : "Too many words picked")
    }

    private func save() {
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let report = WordReport(
            mistake: mistake, words: draft.words.filter(picked.contains), passageText: draft.passageText, split: draft.split,
            correctedText: mistake == .misread ? correctedText.trimmingCharacters(in: .whitespacesAndNewlines) : nil,
            correctedSplit: mistake == .split ? correctedSplit.split(whereSeparator: \.isWhitespace).map(String.init) : nil,
            note: trimmedNote.isEmpty ? nil : trimmedNote, numbers: draft.numbers,
            languagePairID: draft.languagePairID, source: draft.source)
        do {
            let checked = try reporter.check(report, occasion: draft.occasion)
            dismiss()
            onSave(checked, attach ? draft.image : nil)
        } catch WordReporter.Error.splitChangesCharacters {
            error = "The words must use exactly the same characters."
        } catch WordReporter.Error.missingCorrection {
            error = mistake == .split ? "Enter the correct words." : "Enter the correct text."
        } catch {
            self.error = "Couldn't save: \(error.localizedDescription)"
        }
    }

    static func label(_ mistake: WordReport.Mistake) -> String {
        switch mistake {
        case .notText: "Not text (a picture or logo)"
        case .misread: "Wrong characters"
        case .split: "Wrong word split"
        case .meaning: "Wrong reading or meaning"
        }
    }
}

extension WordReporter {
    /// Files a word report from To Learn or practice, with the recent telemetry; a failure is recorded, not shown.
    /// True when it was filed.
    @MainActor func fileInApp(_ report: WordReport, occasion: UUID?, image: ReportImage?, languagePairID: String) async -> Bool {
        do {
            try await file(report, occasion: occasion, image: image, appVersion: AppVersion.current,
                           telemetry: await TelemetryWriter.app.recent(10))
            AppServices.shared.reportChanged()
            return true
        } catch {
            TelemetryWriter.app.record(TelemetryErrorEntry(stage: "wordReport", error: error, languagePairID: languagePairID,
                                                           appVersion: AppVersion.current))
            return false
        }
    }
}

private extension ReportImage {
    /// For the preview; the report itself is encoded when saved.
    var uiImage: UIImage? {
        switch self {
        case .pixels(let image): UIImage(cgImage: image)
        case .encoded(let data): UIImage(data: data)
        }
    }
}

/// Chips side by side, wrapping onto the next line.
private struct FlowLayout: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(in: proposal.width ?? .infinity, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let placed = arrange(in: bounds.width, subviews)
        for (subview, origin) in zip(subviews, placed.origins) {
            subview.place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
        }
    }

    private func arrange(in width: CGFloat, _ subviews: Subviews) -> (origins: [CGPoint], size: CGSize) {
        var origins: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return (origins, CGSize(width: widest, height: y + rowHeight))
    }
}
