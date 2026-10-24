import SwiftUI

/// The main screen's floating bottom bar: a translucent capsule hovering over the
/// content. The photo button sits in the middle of its own layer, so buttons added to either side by
/// later features never move it.
struct BottomBar: View {
    let services: AppServices
    let cameraOpen: Bool
    /// Changes when practice closes, so the due count is read again.
    let practiceRefresh: Bool
    let onPhoto: () -> Void
    let onPractice: () -> Void
    let onAlarms: () -> Void

    var body: some View {
        ZStack {
            PhotoButton(cameraOpen: cameraOpen, action: onPhoto)
        }
        .frame(minWidth: 240)
        // Beside the photo button without widening the bar, so it never covers a screen's own buttons.
        .overlay(alignment: .leading) {
            if !cameraOpen { PracticeButton(services: services, refresh: practiceRefresh, action: onPractice) }
        }
        .overlay(alignment: .trailing) {
            if !cameraOpen { AlarmBarButton(action: onAlarms) }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .capsule)
        .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
        .frame(maxWidth: .infinity)
        .padding(.bottom, 6)
        .animation(.smooth, value: cameraOpen)
    }
}
