import CoreGraphics
import LiteracyKit
import SwiftUI

/// The tapped passage broken into words. Select words and save them to To Learn; fix bad
/// splits with merge (join with next) and split (into characters).
struct WordSheetView: View {
    @State private var model: WordSheetModel
    private let languages: LanguageSettings
    @Environment(\.dismiss) private var dismiss

    init(passage: Passage, image: CGImage, services: AppServices) {
        _model = State(initialValue: WordSheetModel(passage: passage, image: image, services: services))
        languages = services.languages
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(model.passage.text).font(.title3)
                    if let translation = model.passage.translation {
                        Text(translation).foregroundStyle(.secondary)
                    }
                }
                Section {
                    if model.tokens.isEmpty {
                        Text("No \(languages.learningName) words in this text").foregroundStyle(.secondary)
                    }
                    ForEach(Array(model.tokens.enumerated()), id: \.offset) { index, token in
                        WordRow(token: token,
                                isSaved: model.saved.contains(token.text),
                                isSelected: model.selected.contains(index))
                            .contentShape(.rect)
                            .onTapGesture { model.toggle(index) }
                            .disabled(model.saved.contains(token.text))
                            .swipeActions(edge: .trailing) {
                                if token.text.count > 1 {
                                    Button("Split") { model.split(at: index) }.tint(.orange)
                                }
                                if index < model.tokens.count - 1 {
                                    Button("Merge ↓") { model.merge(at: index) }.tint(.indigo)
                                }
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
            .navigationTitle("Words")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if model.selected.isEmpty {
                        Button("Add all") { model.saveAll() }
                            .disabled(model.unsavedIndices.isEmpty)
                    } else {
                        Button("Save \(model.selected.count)") { model.saveSelected() }
                    }
                }
            }
            .sensoryFeedback(.success, trigger: model.saved)
        }
    }
}

private struct WordRow: View {
    let token: WordToken
    let isSaved: Bool
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: isSaved ? "checkmark.circle" : isSelected ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isSaved ? .green : isSelected ? Color.accentColor : .secondary)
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
            if isSaved {
                Label("Saved", systemImage: "checkmark").labelStyle(.titleAndIcon)
                    .font(.caption).foregroundStyle(.green)
            }
        }
    }
}
