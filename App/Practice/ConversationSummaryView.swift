import LiteracyKit
import SwiftUI

/// 013 Story 1: the brief after a talk. Shown once; its right/wrong judgements can be flipped and are saved when it closes.
/// Nothing else of the talk is kept.
struct ConversationSummaryView: View {
    let session: ConversationSession
    let onClose: () -> Void

    var body: some View {
        List {
            Section("Words practised") {
                if session.judgements.isEmpty { Text("No due words came up.").foregroundStyle(.secondary) }
                ForEach(session.judgements, id: \.word) { j in
                    Button { session.flip(j.word) } label: {
                        HStack {
                            Text(j.word).font(.title3)
                            Spacer()
                            Label(j.right ? "Right" : "Wrong", systemImage: j.right ? "checkmark.circle" : "xmark.circle")
                        }
                    }
                    .accessibilityLabel("\(j.word), \(j.right ? "right" : "wrong"). Tap to flip.")
                    .accessibilityIdentifier("summary-word")
                }
            }
            if !session.offered.isEmpty {
                Section("New words") {
                    ForEach(session.offered, id: \.self) { word in
                        Button("Add \(word) to To Learn") { Task { await session.add(word) } }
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
