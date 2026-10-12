import LiteracyKit
import SwiftUI
import UIKit

/// What a word report starts from: the word, its passage as captured, and what goes with it.
struct WordReportDraft: Identifiable {
    let id = UUID()
    let word: String
    let passageText: String
    let split: [String]
    /// The sighting; nil for one without a screen image (keyboard), which allows only meaning.
    let occasion: UUID?
    /// The capture's original screen or the sighting's crop.
    let image: ReportImage?
    let numbers: PassageRecord?
    let source: WordReport.Source
    let languagePairID: String
}

/// Report a wrongly read or split word (008-recognition-quality US3). Not text is the default, so a picture read
/// as text takes one tap more than opening the form (SC-005). `onSave` receives the checked report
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
    @State private var error: String?

    init(draft: WordReportDraft, reporter: WordReporter, onSave: @escaping (WordReport, ReportImage?) -> Void) {
        self.draft = draft
        self.reporter = reporter
        self.onSave = onSave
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
                Section {
                    Text(draft.word).font(.title2)
                    Text(draft.passageText).foregroundStyle(.secondary)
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
                    TextField("Optional", text: $note, axis: .vertical).lineLimit(1...4)
                }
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
                if let error { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle("Report word")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
        }
    }

    private func save() {
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let report = WordReport(
            mistake: mistake, word: draft.word, passageText: draft.passageText, split: draft.split,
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

private extension ReportImage {
    /// For the preview; the report itself is encoded when saved.
    var uiImage: UIImage? {
        switch self {
        case .pixels(let image): UIImage(cgImage: image)
        case .encoded(let data): UIImage(data: data)
        }
    }
}
