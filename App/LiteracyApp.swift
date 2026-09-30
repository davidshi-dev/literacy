import SwiftData
import SwiftUI
import LiteracyKit
import os

@main
struct LiteracyApp: App {
    @State private var services = AppServices.shared
    @State private var router = CaptureRouter.shared

    init() {
        // Reports already copied to the Mac: drop their screen images (constitution I).
        try? FeedbackStore.app.applyPulledManifest()
    }

    var body: some Scene {
        WindowGroup {
            RootView(services: services, router: router)
                .modelContainer(services.store.container)
                #if DEBUG
                .onAppear(perform: loadDebugCapture)
                #endif
        }
    }
}

#if DEBUG
extension LiteracyApp {
    /// Simulator testing without the Shortcut: launch with LITERACY_DEBUG_CAPTURE=/path/to.png.
    func loadDebugCapture() {
        if ProcessInfo.processInfo.environment["LITERACY_RUN_BENCHMARK"] != nil {
            Task { _ = await TranslationBenchmark.runAndRecord(languages: services.languages) }
        }
        guard var path = ProcessInfo.processInfo.environment["LITERACY_DEBUG_CAPTURE"] else { return }
        if !path.hasPrefix("/") { path = URL.documentsDirectory.appending(path: path).path }   // on device
        guard let data = FileManager.default.contents(atPath: path) else { return }
        router.present(imageData: data)
    }
}
#endif

struct RootView: View {
    let services: AppServices
    let router: CaptureRouter
    @AppStorage("setupComplete") private var setupComplete = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var camera = CameraModel()

    var body: some View {
        content
            // Attached here, not to the list: a capture arriving (e.g. the Shortcut cold-
            // launching the app) must be able to replace the list while setup is up.
            .sheet(isPresented: Binding(get: { !setupComplete && isIdle }, set: { _ in })) {
                SetupView(languages: services.languages, onDone: { setupComplete = true })
                    .interactiveDismissDisabled()
            }
            // Telemetry cleanup (007-telemetry-logging FR-007) runs while the app is open, never during a
            // capture, so no capture pays for it: on opening, every 10 minutes, and after closing
            // a capture.
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                while !Task.isCancelled {
                    if isIdle { TelemetryWriter.app.maintain() }
                    try? await Task.sleep(for: .seconds(600))
                }
            }
            .onChange(of: isIdle) { _, idle in
                if idle { TelemetryWriter.app.maintain() }
            }
    }

    private var isIdle: Bool {
        if case .none = router.state { true } else { false }
    }

    @ViewBuilder private var content: some View {
        switch router.state {
        case .showing(let capture):
            TranslatedScreenView(capture: capture, services: services, onClose: router.close)
                .id(capture.id)
        case .unreadable:
            ContentUnavailableView {
                Label("Couldn't read that screenshot", systemImage: "photo.badge.exclamationmark")
            } actions: {
                Button("Close", action: router.close)
            }
        case .camera:
            CameraView(model: camera, onClose: router.close)
                .safeAreaInset(edge: .bottom, spacing: 0) { bar(cameraOpen: true) }
        case .none:
            ToLearnListView(services: services)
                .safeAreaInset(edge: .bottom, spacing: 0) { bar(cameraOpen: false) }
        }
    }

    /// One tap opens the camera, the next takes the photo and opens its translated view (002-viewing-capture FR-013, FR-014).
    private func bar(cameraOpen: Bool) -> some View {
        BottomBar(cameraOpen: cameraOpen) {
            guard cameraOpen else { return router.openCamera() }
            Task {
                guard let data = await camera.capture() else { return }
                router.present(imageData: data, origin: .viewing, mode: "camera")
            }
        }
    }
}
