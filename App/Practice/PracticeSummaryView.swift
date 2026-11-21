import LiteracyKit
import SwiftUI

/// What a session did: the cards answered, how many were right, and the words whose familiarity changed.
struct PracticeSummaryView: View {
    let summary: PracticeSummary
    let onDone: () -> Void

    var body: some View {
        List {
            Section {
                LabeledContent("Cards answered", value: "\(summary.answered)")
                LabeledContent("Right", value: "\(summary.right)")
            }
            if !summary.changes.isEmpty {
                Section("Familiarity changed") {
                    ForEach(summary.changes, id: \.text) { change in
                        HStack {
                            Text(change.text).font(.title3)
                            Spacer()
                            Text("\(change.before.rawValue) → \(change.after.rawValue)").foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            Section {
                Button("Done", action: onDone).accessibilityIdentifier("practice-done")
            }
        }
        .accessibilityIdentifier("practice-summary")
    }
}
