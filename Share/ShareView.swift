import LiteracyKit
import SwiftUI

/// The share sheet's screen: each shared page in the same translated view the camera
/// uses, one at a time, with paging and a note for anything skipped or declined.
struct ShareView: View {
    let items: [NSExtensionItem]
    let onClose: () -> Void
    @State private var services = AppServices(telemetry: .group, openStore: {
        guard let store = try VocabularyStore.sharedIfExists(appGroupID: AppGroup.id) else { throw StoreNotReady() }
        return store
    })
    @State private var batch: ShareBatch?
    /// Every shared item has been read (the first page is shown before that).
    @State private var loaded = false
    @State private var page = 0
    @State private var current: (session: CaptureSession, shown: ContinuousClock.Instant)?
    @State private var noteVisible = true
    /// The page on screen is an image that could not be decoded.
    @State private var unreadable = false

    var body: some View {
        Group {
            if services.storeError != nil {
                message("Open Literacy once, then share again.")
            } else if let batch, loaded, batch.count == 0 {
                message(batch.declined.first ?? "Nothing here can be read.")
            } else if unreadable {
                ContentUnavailableView("Couldn't read this image", systemImage: "photo.badge.exclamationmark")
                    .safeAreaInset(edge: .bottom, spacing: 0) { pager }
                    .overlay(alignment: .topLeading) { Button("Close", systemImage: "xmark", action: onClose).padding() }
            } else if let current {
                TranslatedScreenView(session: current.session, receivedAt: current.shown, mode: "share",
                                     services: services, reports: false, onClose: onClose,
                                     onShowNew: { _ in onClose() })
                    .id(ObjectIdentifier(current.session))
                    .safeAreaInset(edge: .top, spacing: 0) { note }
                    .safeAreaInset(edge: .bottom, spacing: 0) { pager }
            } else {
                ProgressView()
            }
        }
        .task {
            guard services.storeError == nil else { return }
            // The first page shows as soon as its item is read; the rest load behind it and the pager and note catch up.
            let payloads = await PayloadLoader.load(PayloadLoader.Providers(items)) { loadedSoFar in
                let made = ShareIntake.make(loadedSoFar)
                let first = batch == nil || batch?.count == 0
                batch = made
                if first { show(0, of: made) }
            }
            batch = ShareIntake.make(payloads)
            loaded = true
        }
    }

    private func message(_ text: String) -> some View {
        ContentUnavailableView {
            Label(text, systemImage: "square.and.arrow.down")
        } actions: {
            Button("Close", action: onClose)
        }
    }

    /// What was skipped or declined, until dismissed.
    @ViewBuilder private var note: some View {
        if let batch, noteVisible, let notice = batch.notice {
            Button { noteVisible = false } label: {
                Text(notice).font(.footnote).multilineTextAlignment(.leading)
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(.regularMaterial, in: .rect(cornerRadius: 12))
            }
            .buttonStyle(.plain).padding(.horizontal).padding(.top, 44)
            .accessibilityHint("Dismisses this note")
        }
    }

    @ViewBuilder private var pager: some View {
        if let batch, batch.count > 1 {
            HStack {
                Button("Previous", systemImage: "chevron.left") { show(page - 1, of: batch) }
                    .disabled(page == 0)
                Spacer()
                Text("\(page + 1) of \(batch.count)").monospacedDigit()
                Spacer()
                Button("Next", systemImage: "chevron.right") { show(page + 1, of: batch) }
                    .disabled(page == batch.count - 1)
            }
            .labelStyle(.iconOnly).font(.title3).padding(.horizontal, 20).frame(height: 52)
            .background(.regularMaterial)
        }
    }

    /// Replaces the page on screen; the one before it is released, so ten photos are never in memory together.
    private func show(_ index: Int, of batch: ShareBatch) {
        guard batch.count > 0, batch.count > index, index >= 0 else { return }
        page = index
        let shown = ContinuousClock.now
        guard let source = batch.source(at: index) else {
            unreadable = true
            current = nil
            return
        }
        unreadable = false
        switch source {
        case .image(let image):
            current = (services.captureSession(for: image, origin: .viewing), shown)
        case .text(let text):
            current = (services.captureSession(forText: text), shown)
        }
    }
}

struct StoreNotReady: Error {}
