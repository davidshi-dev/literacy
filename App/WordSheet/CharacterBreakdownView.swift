import LiteracyKit
import SwiftUI

/// What each character of a word is built from (022 Story 1): its parts in their places, each with its meaning, that it
/// hints at the sound, or that it is shape only. Tapping a part lists the other To Learn words that contain it. Shows
/// nothing for a language without breakdowns. The lookup runs off the main actor.
struct CharacterBreakdownView: View {
    let word: String
    let services: AppServices
    @State private var characters: [(character: String, breakdown: CharacterBreakdown?)] = []
    @State private var partToList: PartToList?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(characters.enumerated()), id: \.offset) { _, found in
                if let breakdown = found.breakdown {
                    BreakdownRow(character: found.character, breakdown: breakdown) { part in
                        partToList = PartToList(part: part)
                    }
                } else {
                    HStack(alignment: .firstTextBaseline) {
                        Text(found.character).font(.title2)
                        Text("No breakdown known").font(.subheadline).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("breakdown-none-\(found.character)")
                }
            }
        }
        .task(id: word) {
            let language = services.languages.language
            let word = word
            characters = await Task.detached { language.breakdown(of: word) ?? [] }.value
        }
        .sheet(item: $partToList) { item in
            PartWordsView(partToList: item.part, shown: word, services: services)
        }
    }

    private struct PartToList: Identifiable {
        let part: CharacterBreakdown.Part
        var id: String { part.part }
    }
}

private struct BreakdownRow: View {
    let character: String
    let breakdown: CharacterBreakdown
    let onPart: (CharacterBreakdown.Part) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(character).font(.title2)
                .accessibilityLabel("\(character), made of \(breakdown.parts.count) parts")
                .accessibilityIdentifier("breakdown-\(character)")
            ForEach(Array(breakdown.parts.enumerated()), id: \.offset) { index, part in
                Button { onPart(part) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(part.part).font(.title3)
                        Text(Self.place(index, of: breakdown.parts.count, layout: breakdown.layout)).font(.caption)
                            .foregroundStyle(.secondary)
                        Text(Self.role(of: part)).font(.subheadline).foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(part.part), \(Self.place(index, of: breakdown.parts.count, layout: breakdown.layout)), \(Self.role(of: part))")
                .accessibilityHint("Lists your To Learn words that contain this part")
                .accessibilityIdentifier("breakdown-part-\(part.part)")
            }
        }
    }

    /// Where the part sits. Repeats and locks (`other`) have no named places.
    static func place(_ index: Int, of count: Int, layout: CharacterBreakdown.Layout) -> String {
        switch layout {
        case .leftRight: index == 0 ? "left" : index == count - 1 ? "right" : "middle"
        case .topBottom: index == 0 ? "top" : index == count - 1 ? "bottom" : "middle"
        case .enclosing: index == 0 ? "outside" : "inside"
        case .other: "part \(index + 1)"
        }
    }

    static func role(of part: CharacterBreakdown.Part) -> String {
        switch part.role {
        case .sound: part.reading.map { "hints at the sound, \($0)" } ?? "hints at the sound"
        case .meaning: part.gloss.map { "means \($0)" } ?? "shape only"
        case .shape: "shape only"
        }
    }
}

/// The other To Learn words that contain a part, from the kit's `PartIndex`.
private struct PartWordsView: View {
    let partToList: CharacterBreakdown.Part
    private var part: String { partToList.part }
    let shown: String
    let services: AppServices
    @Environment(\.dismiss) private var dismiss
    @State private var words: [String]?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            List {
                if failed {
                    Text("Couldn't load the words that contain \(part)").foregroundStyle(.secondary)
                        .accessibilityIdentifier("part-words-failed")
                } else if let words {
                    if words.isEmpty {
                        Text("No other To Learn words contain \(part)").foregroundStyle(.secondary)
                            .accessibilityIdentifier("part-words-empty")
                    }
                    ForEach(words, id: \.self) { word in
                        Text(word).font(.title3).accessibilityIdentifier("part-word-\(word)")
                    }
                } else {
                    ProgressView()
                }
            }
            .accessibilityIdentifier("part-words")
            .navigationTitle("Words with \(part)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .task {
            let index = PartIndex(store: services.store, language: services.languages.language,
                                  native: services.languages.native.minimalIdentifier)
            do { words = try await index.words(containing: partToList, except: shown) } catch { failed = true }
        }
    }
}
