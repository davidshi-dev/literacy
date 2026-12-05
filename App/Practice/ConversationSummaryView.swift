import LiteracyKit
import SwiftUI

/// 013 Story 1: the brief after a talk. "Keep talking" returns to the talk until it is closed; its right/wrong judgements can be flipped and are saved when it closes.
/// Nothing else of the talk is kept.
struct ConversationSummaryView: View {
    let session: ConversationSession
    let onClose: () -> Void

    var body: some View {
        List {
            Section {
                Button("Keep talking") { Task { await session.resume() } }.accessibilityIdentifier("summary-keep-talking")
            }
            Section("Words practised") {
                if session.judgements.isEmpty { Text("No due words came up.").foregroundStyle(.secondary) }
                ForEach(session.judgements, id: \.word) { j in
                    Button { session.flip(j.word) } label: {
                        VStack(alignment: .leading) {
                            Text(j.word).font(.title3)
                            Text(j.right ? "Right" : "Wrong").font(.subheadline).foregroundStyle(j.right ? .green : .red)
                        }
                        .accessibilityHidden(true)   // the button's label says it all
                    }
                    .accessibilityLabel("\(j.word), \(j.right ? "right" : "wrong"). Tap to flip.")
                    .accessibilityIdentifier("summary-word")
                }
            }
            if !session.newWords.isEmpty {
                Section("New words") {
                    if session.addFailed {
                        Label("The word could not be added. Try again.", systemImage: "exclamationmark.triangle")
                            .font(.footnote).accessibilityIdentifier("summary-add-failed")
                    }
                    ForEach(session.newWords, id: \.word) { item in
                        Button { Task { await session.add(item.word, in: item.sentence) } } label: {
                            VStack(alignment: .leading) {
                                Text(item.word).font(.title3)
                                Text(item.sentence).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityLabel("Add \(item.word) to To Learn. \(item.sentence)")
                        .accessibilityIdentifier("summary-add")
                    }
                }
            }
        }
        .navigationTitle("Summary")
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Close") { Task { await session.saveAnswers(); onClose() } }.accessibilityIdentifier("summary-close")
            }
        }
    }
}
