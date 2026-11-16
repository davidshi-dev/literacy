import AVFoundation
import SwiftUI

/// The Close control's geometry, shared with what must stay clear of it.
private enum CloseControl {
    static let size: CGFloat = 44
    static let margin: CGFloat = 20
    /// Where a view below the control may start: its bottom edge plus a small gap.
    static let clearance = margin + size + 8
}

/// The camera screen: a live preview with a close control. The shutter is the bottom bar's photo button.
struct CameraView: View {
    let model: CameraModel
    let onClose: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.ignoresSafeArea()
            Group {
                switch model.access {
                case .allowed: CameraPreview(model: model)
                case .denied: CameraDeniedView { openURL(URL(string: UIApplication.openSettingsURLString)!) }
                case .unknown: ProgressView().tint(.white)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipShape(.rect(cornerRadius: 32))
            .padding(.horizontal, 6)
            Button("Close", systemImage: "xmark", action: onClose)
                .labelStyle(.iconOnly)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: CloseControl.size, height: CloseControl.size)
                .glassEffect(.regular.interactive(), in: .circle)
                .padding(CloseControl.margin)
        }
        .overlay {
            if let number = model.countdown {
                Text("\(number)")
                    .font(.system(size: 120, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(radius: 12)
                    .id(number)
                    .transition(.scale.combined(with: .opacity))
                    .allowsHitTesting(false)
                    .accessibilityLabel("Taking photo in \(number)")
            }
        }
        .animation(.easeOut(duration: 0.3), value: model.countdown)
        .task { await model.start() }
        .onDisappear { model.cancelCountdown(); model.stop() }
    }
}

/// Shown when camera access was refused (002-viewing-capture edge case): how to allow it.
struct CameraDeniedView: View {
    let openSettings: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Camera is off", systemImage: "camera.fill")
        } description: {
            Text("Allow literacy to use the camera in Settings to photograph text.")
        } actions: {
            Button("Open Settings", action: openSettings).buttonStyle(.borderedProminent)
        }
        .padding(.top, CloseControl.clearance)   // the title ran under the Close control at large text sizes
        .preferredColorScheme(.dark)
    }
}

/// The live preview: pinch to zoom, tap to focus.
private struct CameraPreview: View {
    let model: CameraModel
    @State private var startZoom: CGFloat = 1

    var body: some View {
        PreviewRepresentable(session: model.session, onAspect: { model.previewAspect = $0 }, onTap: model.focus, onPinch: { scale, began in
            if began { startZoom = model.zoom }
            model.setZoom(startZoom * scale)
        })
        .overlay {
            GeometryReader { _ in
                if let mark = model.focusMark {
                    FocusSquare().position(mark.point).id(mark.id)
                }
            }
            .allowsHitTesting(false)
        }
        .overlay(alignment: .bottom) {
            if abs(model.zoom - 1) > 0.05 {
                Text(Double(model.zoom).formatted(.number.precision(.fractionLength(1))) + "×")
                    .font(.subheadline.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .glassEffect(.regular, in: .capsule)
                    .padding(.bottom, 16)
                    .accessibilityIdentifier("zoomLevel")
                    .transition(.opacity)
            }
        }
        .animation(.smooth, value: abs(model.zoom - 1) > 0.05)
    }
}

/// The yellow square that shows where focus was set, then fades.
private struct FocusSquare: View {
    @State private var visible = true

    var body: some View {
        RoundedRectangle(cornerRadius: 6)
            .strokeBorder(.yellow, lineWidth: 1.5)
            .frame(width: 72, height: 72)
            .accessibilityIdentifier("focusSquare")
            .scaleEffect(visible ? 1 : 1.25)
            .opacity(visible ? 1 : 0)
            .onAppear {
                withAnimation(.easeOut(duration: 0.25)) { visible = true }
                withAnimation(.easeIn(duration: 0.4).delay(1)) { visible = false }
            }
    }
}

private struct PreviewRepresentable: UIViewRepresentable {
    let session: AVCaptureSession
    let onAspect: (CGFloat) -> Void
    /// The tapped point for the camera (sensor space) and for the screen.
    let onTap: (CGPoint, CGPoint) -> Void
    /// The pinch's scale since it began, and whether this is its first report.
    let onPinch: (CGFloat, Bool) -> Void

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.onAspect = onAspect
        view.layer.session = session
        view.layer.videoGravity = .resizeAspectFill
        view.isAccessibilityElement = true
        view.accessibilityLabel = "Camera preview"
        view.accessibilityHint = "Pinch to zoom, tap to focus"
        view.accessibilityIdentifier = "cameraPreview"
        view.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap)))
        view.addGestureRecognizer(UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pinch)))
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {
        context.coordinator.parent = self
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    @MainActor final class Coordinator: NSObject {
        var parent: PreviewRepresentable
        init(_ parent: PreviewRepresentable) { self.parent = parent }

        @objc func tap(_ recognizer: UITapGestureRecognizer) {
            guard let view = recognizer.view as? PreviewView else { return }
            let point = recognizer.location(in: view)
            parent.onTap(view.layer.captureDevicePointConverted(fromLayerPoint: point), point)
        }

        @objc func pinch(_ recognizer: UIPinchGestureRecognizer) {
            parent.onPinch(recognizer.scale, recognizer.state == .began)
        }
    }

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        override var layer: AVCaptureVideoPreviewLayer { super.layer as! AVCaptureVideoPreviewLayer }
        var onAspect: ((CGFloat) -> Void)?

        override func layoutSubviews() {
            super.layoutSubviews()
            if bounds.height > 0 { onAspect?(bounds.width / bounds.height) }
        }
    }
}
