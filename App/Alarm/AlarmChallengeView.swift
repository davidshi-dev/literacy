import LiteracyKit
import SwiftUI

/// Where the alert's "Answer" button lands. The cards themselves come with the challenge screen (unit B2); until
/// then this only says how many are left.
struct AlarmChallengeView: View {
    let alarms: AlarmServices
    let onClose: () -> Void

    var body: some View {
        NavigationStack {
            ContentUnavailableView("Answer your cards to stop the alarm", systemImage: "alarm",
                                   description: Text("\(alarms.coordinator.challenge?.needed ?? 0) right answers to go."))
                .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Close", action: onClose) } }
        }
    }
}
