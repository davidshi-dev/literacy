import SwiftData
import SwiftUI
import LiteracyKit
import os

@main
struct LiteracyApp: App {
    @State private var services = AppServices()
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
            Task {
                let result = await TranslationBenchmark.run()
                Logger(subsystem: "com.davidshi.literacy", category: "benchmark").notice("\(result, privacy: .public)")
            }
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

    var body: some View {
        content
            // Attached here, not to the list: a capture arriving (e.g. the Shortcut cold-
            // launching the app) must be able to replace the list while setup is up.
            .sheet(isPresented: Binding(get: { !setupComplete && isIdle }, set: { _ in })) {
                SetupView(languages: services.languages, onDone: { setupComplete = true })
                    .interactiveDismissDisabled()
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
        case .none:
            ToLearnListView(services: services)
        }
    }
}
