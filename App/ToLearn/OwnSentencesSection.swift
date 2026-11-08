import LiteracyKit
import SwiftUI

/// The sentences the user wrote or translated in practice, kept with the word (011 Story 10): the newest 20 with their
/// count, each deletable after a confirmation. The word, its answers and its other sentences stay.
struct OwnSentencesSection: View {
    let wordText: String
    let list: OwnSentenceList
    let delete: (UUID) -> Void
    @State private var asked: UUID?

    var body: some View {
        Section {
            ForEach(list.sentences) { sentence in
                VStack(alignment: .leading, spacing: 4) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(sentence.text).font(.title3).fixedSize(horizontal: false, vertical: true)
                        if let original = sentence.original {
                            Text("Original: \(original)").font(.subheadline).foregroundStyle(.secondary)
                        }
                        HStack {
                            Label(sentence.knew ? "Knew" : "Forgot",
                                  systemImage: sentence.knew ? "checkmark.circle.fill" : "xmark.circle.fill")
                            Text(sentence.kind.title)
                            Text(sentence.writtenAt, format: .dateTime.day().month().year().hour().minute())
                        }
                        .font(.caption).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("own-sentence")
                    Button("Delete sentence", systemImage: "trash", role: .destructive) { asked = sentence.id }
                        .font(.subheadline).buttonStyle(.borderless)
                        .frame(minHeight: 44, alignment: .leading).contentShape(Rectangle())
                        .accessibilityHint("Asks before deleting this sentence of yours; the word stays")
                        .accessibilityIdentifier("own-sentence-delete")
                }
            }
        } header: {
            Text(list.total > list.sentences.count
                 ? "Your sentences: newest \(list.sentences.count) of \(list.total)" : "Your sentences (\(list.total))")
                .accessibilityIdentifier("own-sentences-header")
        }
        .confirmDelete("Delete this sentence of yours?", message: "\(wordText) and its answers stay in To Learn.",
                       isPresented: Binding(get: { asked != nil }, set: { if !$0 { asked = nil } })) {
            if let id = asked { delete(id) }
        }
    }
}
