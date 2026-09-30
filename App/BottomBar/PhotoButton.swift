import SwiftUI

/// The bar's primary button (002-viewing-capture FR-013): a camera icon while the camera is closed,
/// a shutter while it is open.
struct PhotoButton: View {
    let cameraOpen: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                if cameraOpen {
                    Circle().strokeBorder(.white, lineWidth: 4)
                    Circle().fill(.white).padding(8)
                } else {
                    Circle().fill(Color.accentColor)
                    Image(systemName: "camera.fill").font(.title2).foregroundStyle(.white)
                }
            }
            .frame(width: 68, height: 68)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(cameraOpen ? "Take photo" : "Open camera")
        .accessibilityIdentifier("photoButton")
    }
}
