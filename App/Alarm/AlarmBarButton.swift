import SwiftUI

/// The bottom bar's way into the alarm list.
struct AlarmBarButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "alarm")
                .font(.title3)
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel("Alarms")
        .accessibilityIdentifier("alarm-button")
    }
}
