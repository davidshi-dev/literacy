import LiteracyKit
import SwiftUI

/// The language's most common character parts (022 Story 3), rank 1 first, each with its meaning and example
/// characters. A part that the user's To Learn words contain is marked. Both lookups run off the main actor.
struct PartsListView: View {
    let services: AppServices
    @Environment(\.dismiss) private var dismiss
    @State private var parts: [CommonPart]?
    @State private var inUse: Set<String> = []

    var body: some View {
        NavigationStack {
            List {
                if let parts {
                    if parts.isEmpty {
                        Text("No common parts known").foregroundStyle(.secondary).accessibilityIdentifier("parts-empty")
                    }
                    ForEach(parts, id: \.part) { part in
                        let marked = inUse.contains(part.part)
                        let meaning = part.meaning ?? "shape only"
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(part.part).font(.title2)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(meaning).font(.subheadline)
                                Text(part.examples.prefix(5).joined(separator: " ")).font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            if marked { Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint) }
                        }
                        .frame(minHeight: 44)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(part.part), number \(part.rank), \(meaning), in \(part.examples.prefix(5).joined(separator: " ")). "
                                            + (marked ? "In your words" : "Not in your words"))
                        .accessibilityIdentifier("part-row-\(part.part)")
                    }
                } else {
                    ProgressView()
                }
            }
            .accessibilityIdentifier("parts-list")
            .navigationTitle("All parts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .task {
            let language = services.languages.language
            parts = await Task.detached { language.commonParts(limit: 100) }.value
            let index = PartIndex(store: services.store, language: language, native: services.languages.native.minimalIdentifier)
            inUse = (try? await index.partsInUse()) ?? []
        }
    }
}
