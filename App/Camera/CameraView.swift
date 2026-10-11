import AVFoundation
import SwiftUI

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
                case .allowed: CameraPreview(session: model.session)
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
                .frame(width: 44, height: 44)
                .glassEffect(.regular.interactive(), in: .circle)
                .padding(20)
        }
        .task { await model.start() }
        .onDisappear { model.stop() }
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
        .preferredColorScheme(.dark)
    }
}

private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.layer.session = session
        view.layer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {}

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        override var layer: AVCaptureVideoPreviewLayer { super.layer as! AVCaptureVideoPreviewLayer }
    }
}
