import LiteracyKit
import SwiftUI

/// The screenshot with the native-language translation drawn over each passage. Every learnable
/// word on it is added to To Learn automatically; tap a passage for its words. The eye button
/// (or press-and-hold anywhere) shows the original.
struct TranslatedScreenView: View {
    let services: AppServices
    let onClose: () -> Void
    @State private var model: CaptureViewModel
    @State private var showOriginal = false
    @State private var holding = false
    @State private var selected: Passage?
    @State private var showSummary = false

    init(capture: CaptureRouter.Capture, services: AppServices, onClose: @escaping () -> Void) {
        self.services = services
        self.onClose = onClose
        _model = State(initialValue: CaptureViewModel(capture: capture, services: services))
    }

    private var originalVisible: Bool { showOriginal || holding }

    var body: some View {
        NavigationStack {
            screenshot
                .overlay(alignment: .top) { banner }
                .overlay(alignment: .bottomTrailing) { summaryChip }
                #if DEBUG
                .overlay(alignment: .bottom) {
                    if !model.timings.isEmpty {
                        Text(model.timings).font(.caption2.monospaced()).padding(8)
                            .background(.black.opacity(0.75), in: .rect(cornerRadius: 8))
                            .foregroundStyle(.white).padding()
                    }
                }
                #endif
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close", systemImage: "xmark", action: onClose)
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button(originalVisible ? "Show \(services.languages.nativeShortName)" : "Show Original",
                               systemImage: originalVisible ? "character.bubble" : "eye") {
                            showOriginal.toggle()
                        }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        ReportButton(screen: "Translated screen", timings: model.timings)
                    }
                }
        }
        .task { await model.load() }
        .task(id: model.summary) {
            guard model.summary != nil else { return }
            withAnimation { showSummary = true }
            try? await Task.sleep(for: .seconds(4))
            withAnimation { showSummary = false }
        }
        .sheet(item: $selected) { passage in
            WordSheetView(passage: passage, capture: model, services: services)
                .presentationDetents([.medium, .large])
        }
    }

    /// "12 words · 3 new" for a few seconds once collection finishes (spec FR-006); never blocks taps.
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

    private var screenshot: some View {
        let image = Image(decorative: model.image, scale: 1)
        let aspect = CGFloat(model.image.width) / CGFloat(model.image.height)
        return ScrollView {
            image
                .resizable()
                .aspectRatio(aspect, contentMode: .fit)
                .overlay {
                    GeometryReader { geo in
                        if case .ready(let passages, _) = model.state, !originalVisible {
                            ForEach(passages) { passage in
                                PassageOverlay(passage: passage)
                                    .frame(width: Geometry.rect(passage.boundingBox, in: geo.size).width,
                                           height: Geometry.rect(passage.boundingBox, in: geo.size).height)
                                    .position(x: Geometry.rect(passage.boundingBox, in: geo.size).midX,
                                              y: Geometry.rect(passage.boundingBox, in: geo.size).midY)
                                    .onTapGesture { selected = passage }
                            }
                        }
                    }
                }
                .onLongPressGesture(minimumDuration: 0.3, perform: {}, onPressingChanged: { holding = $0 })
        }
        .background(.black)
    }

    @ViewBuilder private var banner: some View {
        switch model.state {
        case .loading:
            ProgressView("Translating…").padding().background(.regularMaterial, in: .capsule).padding()
        case .noLearnableText:
            Text("No \(services.languages.learningName) text found").padding().background(.regularMaterial, in: .capsule).padding()
        case .ready(_, .installed) where model.translating:
            ProgressView("Translating…").font(.footnote).padding(.horizontal, 12).padding(.vertical, 6)
                .background(.regularMaterial, in: .capsule).padding()
        case .ready(_, let availability) where availability != .installed:
            Text("Download \(services.languages.pairName) in Languages to see translations. Tap text for words.")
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

    var body: some View {
        Group {
            if let translation = passage.translation {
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
        .accessibilityLabel(passage.translation ?? passage.text)
        .accessibilityAddTraits(.isButton)
    }
}
