import SwiftUI

/// The main screen's floating bottom bar (002-viewing-capture FR-012): a translucent capsule hovering over the
/// content. The photo button sits in the middle of its own layer, so buttons added to either side by
/// later features never move it.
struct BottomBar: View {
    let cameraOpen: Bool
    let onPhoto: () -> Void

    var body: some View {
        ZStack {
            PhotoButton(cameraOpen: cameraOpen, action: onPhoto)
        }
        .frame(minWidth: 240)
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .capsule)
        .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
        .frame(maxWidth: .infinity)
        .padding(.bottom, 6)
        .animation(.smooth, value: cameraOpen)
    }
}
