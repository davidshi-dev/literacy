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
    /// The room kept for the chip (summary or collection error) at the bottom: boxes stop above it from the first layout,
    /// so none changes size when the chip appears or hides (`PassageOverlayLayout.reserve`).
    @State private var chipHeight: CGFloat = 0
    @State private var selected: Passage?
    /// The translated view as it was when the tapped passage's sheet opened, for a word report.
    @State private var translatedView: ReportImage?
    /// The passages' boxes are drawn from the second frame (see `screenshot(of:)`).
    @State private var overlaysShown = false
    /// The scroll view's height, which already excludes the bars: boxes grow no lower than this.
    @State private var visibleHeight: CGFloat = 0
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
                .background(alignment: .bottomTrailing) { chipSizer }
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
                .measuredAsChip($chipHeight)
        } else if showSummary, let summary = model.summary, summary.words > 0 {
            let label = "\(summary.words) word\(summary.words == 1 ? "" : "s") · \(summary.new) new"
            let chip = Self.chipLabel(label)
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
            .measuredAsChip($chipHeight)
        }
    }

    private static func chipLabel(_ text: String) -> some View {
        Label(text, systemImage: "text.badge.plus")
            .font(.footnote).padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(.regularMaterial, in: .capsule)
            .contentShape(.capsule)
    }

    /// An invisible chip laid out from the start, so its height is known before the real one shows.
    private var chipSizer: some View {
        Self.chipLabel("99 words · 99 new")
            .padding(.horizontal).padding(.bottom, 4)
            .hidden()
            .accessibilityHidden(true)
            .measuredAsChip($chipHeight, identifier: nil)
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
                        // How far each box may grow depends on the boxes only: worked out once per layout.
                        let items = overlaysShown ? PassageOverlayLayout.readingOrder(model.passageModels, box: \.boundingBox) : []
                        let rects = items.map { Geometry.rect($0.boundingBox, in: geo.size) }
                        let bounds = PassageOverlayLayout.growthBounds(
                            content: geo.size, visibleHeight: visibleHeight == 0 ? geo.size.height : visibleHeight,
                            reservedBottom: chipHeight)
                        let rooms = PassageOverlayLayout.rooms(for: rects, in: bounds)
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            PassageOverlay(model: item, rect: rects[index], room: rooms[index], debug: debugMode,
                                           showOriginal: showOriginal)
                                .onTapGesture { open(item.passage) }
                                .accessibilityAction { open(item.passage) }
                        }
                    }
                }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
            visibleHeight = $0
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

private extension View {
    /// Grows `height` to this view's height and keeps it once the view is gone, for what must stay clear of it.
    func measuredAsChip(_ height: Binding<CGFloat>, identifier: String? = "summaryChip") -> some View {
        accessibilityIdentifier(identifier ?? "")
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                height.wrappedValue = PassageOverlayLayout.reserve(height.wrappedValue, measured: $0)
            }
    }
}

private struct PassageOverlay: View {
    let model: PassageModel
    /// The passage's box on the picture, and how far it may grow downward (`PassageOverlayLayout.rooms`).
    let rect: CGRect
    let room: CGFloat
    private var passage: Passage { model.passage }
    /// Debug mode: label a rejected outline with why.
    let debug: Bool
    /// The original is showing: nothing is drawn or tappable, but a screen reader still reads each passage.
    let showOriginal: Bool
    /// Translated text starts at the system text size.
    @ScaledMetric(relativeTo: .body) private var fontSize: CGFloat = 17
    /// Measuring is the costly part of a re-render, so the last fit is kept while nothing it depends on changes.
    @State private var fitCache = FitCache()
    /// The height the translation takes unlimited, as SwiftUI lays it out in the box.
    @State private var fullHeight: CGFloat = 0

    var body: some View {
        let fit = fitCache.fit(translation: passage.isKept && !showOriginal ? passage.translation : nil,
                               fontSize: fontSize, rect: rect, room: room)
        return Group {
            if showOriginal {
                Color.clear
            } else if !passage.isKept {
                // Looks like a picture: outlined, untranslated, tap to keep.
                RoundedRectangle(cornerRadius: 3)
                    .strokeBorder(.white.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .overlay(alignment: .topLeading) {
                        if debug, let rejection = passage.rejection { debugLabel(rejection) }
                    }
            } else if let translation = passage.translation, let fit {
                Text(translation)
                    .font(.system(size: fit.fontSize))
                    // Never more lines than fit, so a cut-short translation ends in "…" (its word sheet shows it in full).
                    .lineLimit(PassageOverlayLayout.lineLimit(
                        forHeight: fit.height, lineHeight: UIFont.systemFont(ofSize: fit.fontSize).lineHeight))
                    .padding(.horizontal, 2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    // SwiftUI may wrap one line more than was measured. Lay the full text out at the box's width and
                    // say "Shortened" when it is taller than the box, not only when the floor size truncated.
                    .background(alignment: .topLeading) {
                        Text(translation).font(.system(size: fit.fontSize))
                            .padding(.horizontal, 2)
                            .fixedSize(horizontal: false, vertical: true)
                            .hidden()
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fullHeight = $0 }
                    }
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
        .accessibilityValue(isShortened(fit) ? "Shortened" : "")
        .accessibilityHint(passage.isKept ? "Opens its words" : "")
        .accessibilityAddTraits(.isButton)
        // The box grows downward from its top, so the picture still lines up with the text it was read from.
        .frame(width: rect.width, height: fit?.height ?? rect.height)
        .position(x: rect.midX, y: rect.minY + (fit?.height ?? rect.height) / 2)
    }

    /// Cut short: the floor size could not hold it, or SwiftUI wrapped it taller than the box.
    private func isShortened(_ fit: PassageOverlayLayout.Fit?) -> Bool {
        guard let fit else { return false }
        return fit.truncated || fullHeight > fit.height + 1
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

/// Grows into the free space, then shrinks to the floor, then truncates (`PassageOverlayLayout.fit`), and remembers the
/// answer for the same translation, size, box and room. Not observed: it is read and filled while the body runs.
@MainActor private final class FitCache {
    private struct Key: Equatable { let translation: String; let fontSize: CGFloat; let rect: CGRect; let room: CGFloat }
    private var last: (key: Key, fit: PassageOverlayLayout.Fit)?

    /// Nil when there is no translation to draw.
    func fit(translation: String?, fontSize: CGFloat, rect: CGRect, room: CGFloat) -> PassageOverlayLayout.Fit? {
        guard let translation else { return nil }
        let key = Key(translation: translation, fontSize: fontSize, rect: rect, room: room)
        if let last, last.key == key { return last.fit }
        let width = PassageOverlayLayout.measuringWidth(forBoxWidth: rect.width)
        let fit = PassageOverlayLayout.fit(boxHeight: rect.height, room: room, fontSize: fontSize) { size in
            let box = (translation as NSString).boundingRect(
                with: CGSize(width: width, height: .greatestFiniteMagnitude), options: .usesLineFragmentOrigin,
                attributes: [.font: UIFont.systemFont(ofSize: size)], context: nil)
            return ceil(box.height)
        }
        last = (key, fit)
        return fit
    }
}
