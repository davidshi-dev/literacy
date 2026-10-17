import LiteracyKit
import SwiftUI
import Translation

/// The screenshot with the native-language translation drawn over each passage. Every learnable
/// word on it is added to To Learn automatically; tap a passage for its words. The eye button
/// shows the original.
struct TranslatedScreenView: View {
    let services: AppServices
    let onClose: () -> Void
    /// False for the overlay opened from the card: no close button, but VoiceOver's escape still does what Close does.
    private let showsClose: Bool
    /// Closes the capture and shows To Learn with only these new words.
    let onShowNew: ([String]) -> Void
    private let model: CaptureSession
    private let receivedAt: ContinuousClock.Instant
    private let mode: String
    @State private var showOriginal = false
    /// The summary chip is up for `summaryVisibleFor` after collection finishes.
    @State private var showSummary = false
    private static let summaryVisibleFor = Duration.seconds(8)
    @State private var selected: Passage?
    /// The translated view as it was when the tapped passage's sheet opened, for a word report.
    @State private var translatedView: ReportImage?
    /// The passages' boxes are drawn from the second frame (see `screenshot(of:)`).
    @State private var overlaysShown = false
    @State private var downloadConfig: TranslationSession.Configuration?
    @AppStorage(DebugMode.key) private var debugMode = false

    /// Reports go to the owner from the app; the share extension has no way to deliver them.
    private let reports: Bool

    init(session: CaptureSession, receivedAt: ContinuousClock.Instant, mode: String, services: AppServices,
         showsClose: Bool = true, reports: Bool = true, onClose: @escaping () -> Void, onShowNew: @escaping ([String]) -> Void) {
        self.services = services
        self.onClose = onClose
        self.showsClose = showsClose
        self.onShowNew = onShowNew
        self.reports = reports
        model = session
        self.receivedAt = receivedAt
        self.mode = mode
    }

    var body: some View {
        NavigationStack {
            screenshot
                .overlay(alignment: .top) {
                    VStack(spacing: 0) {
                        banner
                        problem
                    }
                }
                .overlay(alignment: .bottomTrailing) { summaryChip }
                .overlay(alignment: .bottom) {
                    if debugMode && !model.timings.isEmpty {
                        Text(model.timings).font(.caption2.monospaced()).padding(8)
                            .background(.black.opacity(0.75), in: .rect(cornerRadius: 8))
                            .foregroundStyle(.white).padding()
                            .accessibilityIdentifier("timings")
                            .accessibilityValue(model.figures)
                    }
                }
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if showsClose {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close", systemImage: "xmark", action: onClose)
                        }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button(showOriginal ? "Show \(services.languages.nativeShortName)" : "Show Original",
                               systemImage: showOriginal ? "character.bubble" : "eye") {
                            showOriginal.toggle()
                        }
                    }
                    if reports {
                        ToolbarItem(placement: .primaryAction) {
                            ReportButton(screen: "Translated screen", capture: model)
                        }
                    }
                }
        }
        .accessibilityAction(.escape) { if !showsClose { onClose() } }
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
            try? await Task.sleep(for: Self.summaryVisibleFor)
            withAnimation { showSummary = false }
        }
        .sheet(item: $selected) { passage in
            WordSheetView(passage: passage, capture: model, services: services, translatedView: translatedView,
                          reports: reports)
                .presentationDetents([.medium, .large])
        }
    }

    /// "12 words · 3 new" for 8 s once collection finishes. A tap in that time opens To Learn with the
    /// new words. Taps elsewhere pass through its margin.
    @ViewBuilder private var summaryChip: some View {
        if let error = model.collectError {
            Text(error).font(.footnote).padding(.horizontal, 12).padding(.vertical, 6)
                .background(.regularMaterial, in: .capsule).padding()
                .allowsHitTesting(false)
        } else if showSummary, let summary = model.summary, summary.words > 0 {
            let label = "\(summary.words) word\(summary.words == 1 ? "" : "s") · \(summary.new) new"
            let chip = Label(label, systemImage: "text.badge.plus")
                .font(.footnote).padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(.regularMaterial, in: .capsule)
                .contentShape(.capsule)
            Group {
                if summary.new > 0 {
                    Button { onShowNew(summary.newTexts.sorted()) } label: { chip }
                        .buttonStyle(.plain)
                        .accessibilityLabel(label.replacingOccurrences(of: " · ", with: ", "))
                        .accessibilityHint("Opens To Learn with the new words")
                } else {
                    chip.allowsHitTesting(false)
                }
            }
            .padding(.horizontal).padding(.bottom, 4)
            .transition(.opacity)
        }
    }

    /// The picture with its passages drawn over it, or, for shared text, the passages one under another.
    @ViewBuilder private var screenshot: some View {
        if let picture = model.image { screenshot(of: picture) } else { sharedText }
    }

    /// Shared text: each passage with its translation under it; tap for its words.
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
                    // Each passage is its own model, so a translation or a correction redraws that
                    // passage only, and its box is worked out once per layout. The boxes follow the picture by
                    // one frame, so a long screen's first frame is not the picture and its boxes together.
                    GeometryReader { geo in
                        ForEach(overlaysShown ? PassageOverlayLayout.readingOrder(model.passageModels, box: \.boundingBox) : []) { item in
                            let rect = Geometry.rect(item.boundingBox, in: geo.size)
                            PassageOverlay(model: item, height: rect.height, debug: debugMode, showOriginal: showOriginal)
                                .frame(width: rect.width, height: rect.height)
                                .position(x: rect.midX, y: rect.midY)
                                .onTapGesture { open(item.passage) }
                                .accessibilityAction { open(item.passage) }
                        }
                    }
                }
        }
        .background(.black)
        .task {
            await Task.yield()
            overlaysShown = true
        }
    }

    /// What went wrong after passages were shown: they stay, the
    /// banner says what is missing and offers a retry.
    @ViewBuilder private var problem: some View {
        let (done, total) = model.translationProgress
        if let error = model.error {
            notice("Translation stopped (\(done) of \(total) translated): \(error)") { await model.retranslate() }
        } else if !model.failedAccepts.isEmpty {
            notice("Couldn't add that one") {
                for id in model.failedAccepts { await model.accept(id) }
            }
        } else if case .ready(_, .installed) = model.state, !model.translating, done < total {
            notice("\(done) of \(total) translated") { await model.retranslate() }
        }
    }

    private func notice(_ text: String, retry: @escaping () async -> Void) -> some View {
        HStack {
            Text(text)
            Button("Retry") { Task { await retry() } }.buttonStyle(.borderedProminent)
        }
        .font(.footnote).padding(.horizontal, 12).padding(.vertical, 8)
        .background(.regularMaterial, in: .rect(cornerRadius: 12)).padding()
    }

    /// A picture-like outline is kept on tap.
    private func open(_ passage: Passage) {
        if passage.isKept { translatedView = ReportButton.snapshot(); selected = passage } else { Task { await model.accept(passage.id) } }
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
    let model: PassageModel
    /// The box's height, which sets how many lines a paragraph's translation may use.
    let height: CGFloat
    private var passage: Passage { model.passage }
    /// Debug mode: label a rejected outline with why.
    let debug: Bool
    /// The original is showing: nothing is drawn or tappable, but a screen reader still reads each passage.
    let showOriginal: Bool
    /// Translated text starts at the system text size.
    @ScaledMetric(relativeTo: .body) private var fontSize: CGFloat = 17

    var body: some View {
        Group {
            if showOriginal {
                Color.clear
            } else if !passage.isKept {
                // Looks like a picture: outlined, untranslated, tap to keep.
                RoundedRectangle(cornerRadius: 3)
                    .strokeBorder(.white.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .overlay(alignment: .topLeading) {
                        if debug, let rejection = passage.rejection { debugLabel(rejection) }
                    }
            } else if let translation = passage.translation {
                Text(translation)
                    .font(.system(size: fontSize))
                    .minimumScaleFactor(PassageOverlayLayout.minimumScale(forFontSize: fontSize))
                    .lineLimit(PassageOverlayLayout.lineLimit(forHeight: height, fontSize: fontSize))   // a longer passage ends in "…"; its word sheet shows it in full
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
        .allowsHitTesting(!showOriginal)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(passage.isKept ? "Opens its words" : "")
        .accessibilityAddTraits(.isButton)
    }

    private var accessibilityLabel: String {
        if !passage.isKept { return "Picture: \(passage.text). Tap to translate." }
        return showOriginal ? passage.text : passage.translation ?? passage.text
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
