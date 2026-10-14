import LiteracyKit
import SwiftUI

/// The bottom bar's way into practice: one tap opens it, and the badge says how many words are due.
struct PracticeButton: View {
    let services: AppServices
    /// Changes when practice closes, so the count is read again.
    let refresh: Bool
    let action: () -> Void
    @State private var due = 0

    var body: some View {
        Button(action: action) {
            Image(systemName: "rectangle.on.rectangle.angled")
                .font(.title3)
                .frame(minWidth: 44, minHeight: 44)
                .overlay(alignment: .topTrailing) {
                    if due > 0 {
                        Text("\(min(due, 99))")
                            .font(.caption2.bold()).foregroundStyle(.white)
                            .padding(.horizontal, 5).background(.red, in: .capsule)
                    }
                }
        }
        .accessibilityLabel(due > 0 ? "Practice, \(due) words due" : "Practice")
        .accessibilityIdentifier("practice-button")
        .task(id: refresh) { due = await services.practiceCounts()?.dueNow ?? 0 }
    }
}
