import LiteracyKit
import SwiftUI
import Translation

/// The screenshot with the native-language translation drawn over each passage. Every learnable
/// word on it is added to To Learn automatically; tap a passage for its words. The eye button
/// shows the original.
struct TranslatedScreenView: View {
    let services: AppServices
    let onClose: () -> Void
    private let model: CaptureSession
    private let receivedAt: ContinuousClock.Instant
    private let mode: String
    @State private var showOriginal = false
    @State private var selected: Passage?
    /// The translated view as it was when the tapped passage's sheet opened, for a word report.
    @State private var translatedView: Data?
    @State private var showSummary = false
    @State private var downloadConfig: TranslationSession.Configuration?
    @AppStorage(DebugMode.key) private var debugMode = false

    init(capture: CaptureRouter.Capture, services: AppServices, onClose: @escaping () -> Void) {
        self.services = services
        self.onClose = onClose
        model = capture.session
        receivedAt = capture.receivedAt
        mode = capture.mode
    }


    var body: some View {
        NavigationStack {
            screenshot
                .overlay(alignment: .top) { banner }
                .overlay(alignment: .bottomTrailing) { summaryChip }
                .overlay(alignment: .bottom) {
                    if debugMode && !model.timings.isEmpty {
                        Text(model.timings).font(.caption2.monospaced()).padding(8)
                            .background(.black.opacity(0.75), in: .rect(cornerRadius: 8))
                            .foregroundStyle(.white).padding()
                    }
                }
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close", systemImage: "xmark", action: onClose)
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button(showOriginal ? "Show \(services.languages.nativeShortName)" : "Show Original",
                               systemImage: showOriginal ? "character.bubble" : "eye") {
                            showOriginal.toggle()
                        }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        ReportButton(screen: "Translated screen", capture: model)
                    }
                }
        }
        .task {
            await model.run(mode: mode, startup: .now - receivedAt)
        }
        // The system download prompt, from the banner's Download button; translates on success.
        .translationTask(downloadConfig) { session in
            await LanguagePackRow.prepare(session)
            await model.retranslate()
        }
        .task(id: model.summary) {
            guard model.summary != nil else { return }
            withAnimation { showSummary = true }
            try? await Task.sleep(for: .seconds(4))
            withAnimation { showSummary = false }
        }
        .sheet(item: $selected) { passage in
            WordSheetView(passage: passage, capture: model, services: services, translatedView: translatedView)
                .presentationDetents([.medium, .large])
        }
    }

    /// "12 words · 3 new" for a few seconds once collection finishes (001-screenshot-translate-and-capture FR-027); never blocks taps.
    @ViewBuilder private var summaryChip: some View {
        if let error = model.collectError {
            Text(error).font(.footnote).padding(.horizontal, 12).padding(.vertical, 6)
                .background(.regularMaterial, in: .capsule).padding()
        } else if showSummary, let summary = model.summary, summary.words > 0 {
            Label("\(summary.words) word\(summary.words == 1 ? "" : "s") · \(summary.new) new",
                  systemImage: "text.badge.plus")
                .font(.footnote).padding(.horizontal, 12).padding(.vertical, 6)
                .background(.regularMaterial, in: .capsule).padding()
                .allowsHitTesting(false)
                .transition(.opacity)
        }
    }

    /// The picture with its passages drawn over it, or, for shared text, the passages one under another.
    @ViewBuilder private var screenshot: some View {
        if let picture = model.image { screenshot(of: picture) } else { sharedText }
    }

    /// Shared text (002-viewing-capture FR-017): each passage with its translation under it; tap for its words.
    private var sharedText: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if case .ready(let passages, _) = model.state {
                    ForEach(passages) { passage in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(passage.text).font(.title3)
                            if !showOriginal, let translation = passage.translation {
                                Text(translation).foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                        .onTapGesture { translatedView = ReportButton.snapshot(); selected = passage }
                    }
                }
            }
            .padding()
            .padding(.top, 60)
        }
        .background(Color(.systemBackground))
    }

    private func screenshot(of picture: CGImage) -> some View {
        let image = Image(decorative: picture, scale: 1)
        let aspect = CGFloat(picture.width) / CGFloat(picture.height)
        return ScrollView {
            image
                .resizable()
                .aspectRatio(aspect, contentMode: .fit)
                .overlay {
                    GeometryReader { geo in
                        if case .ready(let passages, _) = model.state, !showOriginal {
                            ForEach(passages) { passage in
                                PassageOverlay(passage: passage, debug: debugMode)
                                    .frame(width: Geometry.rect(passage.boundingBox, in: geo.size).width,
                                           height: Geometry.rect(passage.boundingBox, in: geo.size).height)
                                    .position(x: Geometry.rect(passage.boundingBox, in: geo.size).midX,
                                              y: Geometry.rect(passage.boundingBox, in: geo.size).midY)
                                    .onTapGesture {
                                        // A picture-like outline is kept on tap (008-recognition-quality FR-004).
                                        if passage.isKept { translatedView = ReportButton.snapshot(); selected = passage } else { Task { await model.accept(passage.id) } }
                                    }
                            }
                        }
                    }
                }
        }
        .background(.black)
    }

    private func startDownload() {
        let config = TranslationSession.Configuration(source: services.languages.language.locale,
                                                      target: services.languages.native)
        if downloadConfig == config { downloadConfig?.invalidate() } else { downloadConfig = config }
    }

    @ViewBuilder private var banner: some View {
        switch model.state {
        case .loading:
            ProgressView("Translating…").padding().background(.regularMaterial, in: .capsule).padding()
        case .noLearnableText:
            Text("\(services.languages.learningName) not detected").padding().background(.regularMaterial, in: .capsule).padding()
        case .ready(let passages, _) where !passages.contains(where: \.isKept):
            Text("Nothing translated: the \(services.languages.learningName) here looks like pictures. Tap an outline to translate it.")
                .font(.footnote).padding().background(.regularMaterial, in: .rect(cornerRadius: 12)).padding()
        case .ready(_, .installed) where model.translating:
            ProgressView("Translating…").font(.footnote).padding(.horizontal, 12).padding(.vertical, 6)
                .background(.regularMaterial, in: .capsule).padding()
        case .ready(_, .downloadable):
            VStack(spacing: 8) {
                Text("To see translations, download the \(services.languages.pairName) language pack. It's a one-time download; after that, translation works offline. You can still tap text for words.")
                Button("Download \(services.languages.pairName)", systemImage: "arrow.down.circle", action: startDownload)
                    .buttonStyle(.borderedProminent)
            }
            .font(.footnote).padding().background(.regularMaterial, in: .rect(cornerRadius: 12)).padding()
        case .ready(_, .unsupported):
            Text("Your iPhone can't translate \(services.languages.learningName) into \(services.languages.nativeName). Tap text for words, or choose another language in More → Languages.")
                .font(.footnote).padding().background(.regularMaterial, in: .rect(cornerRadius: 12)).padding()
        case .failed(let message):
            Text(message).padding().background(.regularMaterial, in: .capsule).padding()
        default:
            EmptyView()
        }
    }
}

private struct PassageOverlay: View {
    let passage: Passage
    /// Debug mode: label a rejected outline with why (008-recognition-quality FR-006).
    let debug: Bool

    var body: some View {
        Group {
            if !passage.isKept {
                // Looks like a picture (008-recognition-quality FR-004): outlined, untranslated, tap to keep.
                RoundedRectangle(cornerRadius: 3)
                    .strokeBorder(.white.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .overlay(alignment: .topLeading) {
                        if debug, let rejection = passage.rejection { debugLabel(rejection) }
                    }
            } else if let translation = passage.translation {
                Text(translation)
                    .font(.system(size: 17))
                    .minimumScaleFactor(0.4)
                    .lineLimit(2)
                    .padding(.horizontal, 2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .background(Color(.systemBackground).opacity(0.92))
                    .foregroundStyle(.primary)
            } else {
                Color.accentColor.opacity(0.15)   // untranslated but tappable
            }
        }
        .clipShape(.rect(cornerRadius: 3))
        .contentShape(.rect)
        .accessibilityLabel(passage.isKept ? passage.translation ?? passage.text : "Picture: \(passage.text). Tap to translate.")
        .accessibilityAddTraits(.isButton)
    }

    /// e.g. "picture ×4.5 · 0.5" or "low confidence · 0.3".
    private func debugLabel(_ rejection: PassageRejection) -> some View {
        let reason = switch rejection {
        case .pictureLike: "picture ×" + passage.relativeHeight.formatted(.number.precision(.fractionLength(1)))
        case .lowConfidence: "low confidence"
        }
        return Text("\(reason) · \(passage.confidence.formatted(.number.precision(.fractionLength(1))))")
            .font(.caption2.monospaced()).padding(2)
            .background(.black.opacity(0.75)).foregroundStyle(.white)
            .fixedSize()
    }
}
