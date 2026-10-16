import LiteracyKit
import SwiftUI

/// The keyboard's learned candidate choices (004, story 4): a button that forgets them, after a confirmation.
/// Disabled, and says why, while nothing has been learned. The folder is looked at off the main actor.
struct ClearLearnedChoicesRow: View {
    @State private var hasLearned = false
    @State private var confirming = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button("Clear learned choices", role: .destructive) { confirming = true }
                .disabled(!hasLearned)
                .accessibilityLabel("Clear learned choices")
                .accessibilityHint("The keyboard forgets which words you chose and puts words back in their usual order.")
                .accessibilityIdentifier("clear-learned-choices")
            Text(hasLearned
                 ? "The keyboard puts words you chose before first. This puts them back in their usual order."
                 : "Nothing to clear yet: the keyboard hasn't learned any choices.")
                .font(.footnote).foregroundStyle(.secondary)
                .accessibilityIdentifier("learned-choices-note")
        }
        .confirmationDialog("Forget the words you chose on the keyboard?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Clear learned choices", role: .destructive) {
                hasLearned = false
                Task {
                    // Read back from disk, so the row shows what is true once the folder is empty.
                    hasLearned = await Task.detached { () -> Bool in
                        LearnedChoices.shared.clear()
                        return LearnedChoices.shared.hasLearned
                    }.value
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Words go back to their usual order. Your To Learn list is not changed.")
        }
        .task(id: scenePhase) {
            if scenePhase == .active { hasLearned = await Task.detached { LearnedChoices.shared.hasLearned }.value }
        }
    }
}
