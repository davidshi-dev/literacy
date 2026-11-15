import SwiftUI

/// The bar's primary button: a camera icon while the camera is closed,
/// a shutter while it is open.
struct PhotoButton: View {
    static let diameter: CGFloat = 68
    let cameraOpen: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                if cameraOpen {
                    Circle().strokeBorder(.white, lineWidth: 4)
                    Circle().fill(.white).padding(8)
                } else {
                    Circle().fill(LinearGradient(colors: [.accentColor, .accentColor.mix(with: .indigo, by: 0.45)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: "camera.fill").font(.title2).foregroundStyle(.white)
                }
            }
            .frame(width: Self.diameter, height: Self.diameter)
            .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(cameraOpen ? "Take photo" : "Open camera")
        .accessibilityIdentifier("photoButton")
    }
}

/// A small spring when pressed, so the button feels physical.
private struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.4), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .medium), trigger: configuration.isPressed) { _, pressed in pressed }
    }
}
