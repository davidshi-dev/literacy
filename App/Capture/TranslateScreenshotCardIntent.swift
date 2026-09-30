import AppIntents
import CoreGraphics
import ImageIO
import LiteracyKit
import SwiftUI
import UniformTypeIdentifiers

/// 009-capture-card: the same capture as the overlay (`CaptureSession`), shown as a card over the app the
/// screenshot came from instead of bringing literacy to the front. The card appears once the
/// passages are prepared (crops, text, reading) and fills in translations as they arrive via
/// `CaptureCardSnippetIntent.reload()`.
struct TranslateScreenshotCardIntent: AppIntent {
    static let title: LocalizedStringResource = "Translate Screenshot (Card)"
    static let description = IntentDescription("Shows the translation as a card over the current app, without opening literacy.")
    /// Starts in the background; continues in the foreground only when the owner taps Open.
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]

    @Parameter(title: "Screenshot", supportedContentTypes: [.image],
               inputConnectionBehavior: .connectToPreviousIntentResult)
    var screenshot: IntentFile

    static var parameterSummary: some ParameterSummary {
        Summary("Translate \(\.$screenshot) as a card")
    }

    /// Shows the card as a confirmation, so the system pins an Open button beside its dismiss
    /// button (009-capture-card FR-014). Open closes the card and shows the capture in the overlay;
    /// dismissing ends here. Waiting for the owner also keeps literacy running while the card
    /// fills in.
    @MainActor
    func perform() async throws -> some IntentResult {
        let received = ContinuousClock.now
        guard AppServices.shared.storeError == nil else {
            // The To Learn list can't be opened: don't collect words into a stand-in (001 FR-056).
            CaptureCard.shared.show(unreadable: "Couldn't open your To Learn list. Open literacy.")
            try? await requestConfirmation(actionName: .open, snippetIntent: CaptureCardSnippetIntent())
            return .result()
        }
        guard let source = CGImageSourceCreateWithData(screenshot.data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            CaptureCard.shared.show(unreadable: "Couldn't read that screenshot")
            try? await requestConfirmation(actionName: .open, snippetIntent: CaptureCardSnippetIntent())
            return .result()
        }
        await CaptureCard.shared.show(AppServices.shared.captureSession(for: image), receivedAt: received)
        do {
            try await requestConfirmation(actionName: .open, snippetIntent: CaptureCardSnippetIntent())
        } catch {
            return .result()   // dismissed
        }
        guard let session = CaptureCard.shared.openable else { return .result() }
        try await continueInForeground(nil, alwaysConfirm: false)
        CaptureRouter.shared.show(session)
        return .result()
    }
}

/// Redrawn by the system each time `reload()` is called, from `CaptureCard.shared`.
struct CaptureCardSnippetIntent: SnippetIntent {
    static let title: LocalizedStringResource = "Screenshot Translation"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult & ShowsSnippetView {
        .result(view: CaptureCard.shared.view)
    }
}

/// The card's ◀ ▶ buttons. Turning the page redraws the card.
struct CaptureCardPageIntent: AppIntent {
    static let title: LocalizedStringResource = "Turn Card Page"
    static let isDiscoverable = false

    @Parameter(title: "Forward") var forward: Bool

    init() {}

    init(forward: Bool) {
        self.forward = forward
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        CaptureCard.shared.turnPage(forward: forward)
        return .result()
    }
}

/// The capture the card shows. One at a time: a new screenshot replaces the previous one.
@MainActor
final class CaptureCard {
    static let shared = CaptureCard()

    /// The card is archived and sent to the system on every redraw, and a busy screen has 70+
    /// passages: keep its crops small and its redraws few.
    private static let cropLongSide = 450
    /// Cards holding 30+ passages came back empty on device; ~20 always showed.
    private static let pageSize = 10
    /// The card's screenshot is dropped after this, or when the next capture replaces it (FR-018).
    private static let keepFor = Duration.seconds(300)
    private static let redrawInterval = Duration.milliseconds(500)

    private var session: CaptureSession?
    private var unreadable: String?
    private var finished = false
    private var thumbnails: [UUID: Data] = [:]
    private var redrawPending = false
    private var page = 0
    private var expired = false

    /// The capture the card's Open button shows, while it is still kept.
    var openable: CaptureSession? { session }

    func show(unreadable message: String) {
        session = nil
        unreadable = message
        expired = false
    }

    /// Starts `session` and returns once the card has something to show; translation and
    /// collection carry on afterwards, redrawing the card as they go.
    func show(_ session: CaptureSession, receivedAt: ContinuousClock.Instant) async {
        self.session = session
        unreadable = nil
        finished = false
        thumbnails = [:]
        page = 0
        expired = false
        let startup = ContinuousClock.now - receivedAt
        // Weak, so a capture replaced before the timer fires is released at once.
        Task { [weak session] in
            try? await Task.sleep(for: Self.keepFor)
            guard let session, self.session === session else { return }
            self.session = nil
            thumbnails = [:]
            expired = true
            CaptureCardSnippetIntent.reload()
        }
        await withCheckedContinuation { (shown: CheckedContinuation<Void, Never>) in
            var resumed = false
            func resumeOnce() {
                guard !resumed else { return }
                resumed = true
                shown.resume()
            }
            // Weak: the session owns this closure, and must be released with its screenshot.
            session.onUpdate = { [weak self, weak session] in
                guard let session else { return }
                if Self.canShow(session) { resumeOnce() }
                if self?.session === session { self?.redrawSoon() }
            }
            Task {
                await session.run(mode: "card", startup: startup)
                await session.collection()
                if self.session === session {
                    finished = true
                    CaptureCardSnippetIntent.reload()
                }
                resumeOnce()
            }
        }
    }

    func turnPage(forward: Bool) {
        guard case .ready(let passages, _) = session?.state else { return }
        let last = max(0, (passages.count { $0.isKept } - 1) / Self.pageSize)
        page = min(max(page + (forward ? 1 : -1), 0), last)
    }

    /// Coalesces a burst of updates (one per translation) into one redraw per interval.
    private func redrawSoon() {
        guard !redrawPending else { return }
        redrawPending = true
        Task {
            try? await Task.sleep(for: Self.redrawInterval)
            redrawPending = false
            CaptureCardSnippetIntent.reload()
        }
    }

    private func thumbnail(_ id: UUID, from crop: Data?) -> Data? {
        if let cached = thumbnails[id] { return cached }
        guard let crop, let thumbnail = Crop.thumbnail(crop, maxLongSide: Self.cropLongSide) else { return nil }
        thumbnails[id] = thumbnail
        return thumbnail
    }

    /// Passages with their crops and readings, or a screen that has nothing to prepare.
    private static func canShow(_ session: CaptureSession) -> Bool {
        switch session.state {
        case .loading: false
        // Everything rejected as pictures: nothing to prepare, the card just says so (008-recognition-quality).
        case .ready(let passages, _): !session.prepared.isEmpty || !passages.contains(where: \.isKept)
        case .noLearnableText, .failed: true
        }
    }

    var view: CaptureCardView {
        if expired { return CaptureCardView(result: .failed("This capture has expired. Capture the screen again.")) }
        guard let session else { return CaptureCardView(result: .failed(unreadable ?? "No capture")) }
        // Debug mode's timing line, as on the overlay (007-telemetry-logging).
        let stats = finished && UserDefaults.standard.bool(forKey: DebugMode.key) ? session.timings : nil
        switch session.state {
        case .loading:
            return CaptureCardView(result: .translating)
        case .noLearnableText:
            return CaptureCardView(result: .noLearnableText, stats: stats)
        case .failed(let message):
            return CaptureCardView(result: .failed(message), stats: stats)
        case .ready(let all, let availability):
            // Passages rejected as pictures aren't listed, only counted (008-recognition-quality FR-008).
            let passages = all.filter(\.isKept)
            let pages = max(1, (passages.count + Self.pageSize - 1) / Self.pageSize)
            let shown = passages.dropFirst(page * Self.pageSize).prefix(Self.pageSize)
            let rows = shown.map { passage in
                CaptureCardView.Row(id: passage.id, crop: thumbnail(passage.id, from: session.prepared[passage.id]?.cropJPEG),
                                    text: passage.text,
                                    reading: session.prepared[passage.id]?.reading, translation: passage.translation)
            }
            return CaptureCardView(result: .ready(availability), rows: Array(rows), hidden: session.hiddenCount,
                                   stats: stats, page: pages > 1 ? .init(number: page + 1, of: pages) : nil)
        }
    }
}

struct CaptureCardView: View {
    enum Outcome {
        case translating
        case ready(TranslationAvailability)
        case noLearnableText
        case failed(String)
    }

    /// One passage: where it was on screen, the text, its reading and its translation.
    struct Row: Identifiable {
        let id: UUID
        let crop: Data?
        let text: String
        let reading: String?
        let translation: String?
    }

    struct Page {
        let number: Int
        let of: Int
    }

    let result: Outcome
    var rows: [Row] = []
    /// Passages rejected as pictures, shown in the overlay after Open (008-recognition-quality FR-008).
    var hidden = 0
    var stats: String?
    var page: Page?

    var body: some View {
        // No ScrollView: snippets are archived like widgets, which draw a ScrollView as a yellow
        // placeholder; the system scrolls a tall card itself.
        VStack(alignment: .leading, spacing: 16) {
            switch result {
            case .translating:
                ProgressView("Reading the screen…")
            case .ready(let availability):
                if let page { pageControls(page) }
                if availability == .downloadable {
                    Text("Language pack not downloaded — open literacy to download it.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                ForEach(rows) { row in
                    VStack(alignment: .leading, spacing: 4) {
                        if let crop = row.crop, let image = UIImage(data: crop) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: .infinity, maxHeight: 120, alignment: .leading)
                                .clipShape(.rect(cornerRadius: 4))
                        }
                        Text(row.text).font(.title3).fixedSize(horizontal: false, vertical: true)
                        if let reading = row.reading {
                            Text(reading).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Text(row.translation ?? "Translating…")
                            .font(.body)
                            .foregroundStyle(row.translation == nil ? .secondary : .primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if let page { pageControls(page) }
                if hidden > 0 {
                    Text("\(hidden) hidden as picture\(hidden == 1 ? "" : "s") — Open to see \(hidden == 1 ? "it" : "them")")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            case .noLearnableText:
                Text("No text to learn on this screen").font(.headline)
            case .failed(let message):
                Label(message, systemImage: "exclamationmark.triangle").font(.headline)
            }
            if let stats {
                Text(stats).font(.caption2.monospaced()).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
    }

    private func pageControls(_ page: Page) -> some View {
        HStack {
            Button(intent: CaptureCardPageIntent(forward: false)) { Image(systemName: "chevron.left") }
                .disabled(page.number == 1)
            Spacer()
            Text("Page \(page.number) of \(page.of)").font(.footnote).foregroundStyle(.secondary)
            Spacer()
            Button(intent: CaptureCardPageIntent(forward: true)) { Image(systemName: "chevron.right") }
                .disabled(page.number == page.of)
        }
        .buttonStyle(.bordered)
    }
}
