import LiteracyKit
import SwiftUI

/// Spike (T022): one fixed sentence through the real session, to see whether translation runs in an extension.
struct ShareView: View {
    let onClose: () -> Void
    @State private var services = AppServices(openStore: {
        guard let store = try VocabularyStore.sharedIfExists(appGroupID: AppGroup.id) else { throw StoreNotReady() }
        return store
    })
    @State private var session: CaptureSession?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                if services.storeError != nil {
                    Text("Open Literacy once, then share again.")
                } else if let session {
                    switch session.state {
                    case .ready(let passages, let availability):
                        Text("availability: \(String(describing: availability))").font(.caption)
                        ForEach(passages) { Text("\($0.text) → \($0.translation ?? "…")") }
                    default:
                        Text("\(String(describing: session.state))")
                    }
                    Text(session.timings).font(.caption2.monospaced())
                }
                Spacer()
            }
            .padding()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", action: onClose) } }
        }
        .task {
            guard services.storeError == nil else { return }
            let session = CaptureSession(text: "今天天气很好。我想学中文。", pipeline: services.pipeline,
                                         language: services.languages.language,
                                         native: services.languages.native.minimalIdentifier, store: services.store,
                                         telemetry: CaptureTelemetry(languagePairID: services.languages.pairID,
                                                                     appVersion: "share-spike"))
            self.session = session
            await session.run(mode: "share", startup: .zero)
        }
    }
}

struct StoreNotReady: Error {}
