import SwiftData
import SwiftUI
import LiteracyKit

@main
struct LiteracyApp: App {
    @State private var services = AppServices()
    @State private var router = CaptureRouter.shared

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
        guard let path = ProcessInfo.processInfo.environment["LITERACY_DEBUG_CAPTURE"],
              let data = FileManager.default.contents(atPath: path) else { return }
        router.present(imageData: data)
    }
}
#endif

struct RootView: View {
    let services: AppServices
    let router: CaptureRouter
    @AppStorage("setupComplete") private var setupComplete = false

    var body: some View {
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
                .sheet(isPresented: Binding(get: { !setupComplete }, set: { if !$0 { setupComplete = true } })) {
                    SetupView(onDone: { setupComplete = true })
                        .interactiveDismissDisabled()
                }
        }
    }
}
