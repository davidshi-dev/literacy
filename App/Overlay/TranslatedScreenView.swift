import LiteracyKit
import SwiftUI

/// The screenshot with the native-language translation drawn over each passage. Tap a passage for its words;
/// the eye button (or press-and-hold anywhere) shows the original.
struct TranslatedScreenView: View {
    let services: AppServices
    let onClose: () -> Void
    @State private var model: CaptureViewModel
    @State private var showOriginal = false
    @State private var holding = false
    @State private var selected: Passage?
    @State private var addedMessage: String?

    init(capture: CaptureRouter.Capture, services: AppServices, onClose: @escaping () -> Void) {
        self.services = services
        self.onClose = onClose
        _model = State(initialValue: CaptureViewModel(capture: capture, pipeline: services.pipeline,
                                                      languagePairID: services.languages.pairID))
    }

    private var originalVisible: Bool { showOriginal || holding }

    var body: some View {
        NavigationStack {
            screenshot
                .overlay(alignment: .top) { banner }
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
                        ReportButton(screen: "Translated screen")
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Menu("More", systemImage: "ellipsis") {
                            Button("Add all on screen", systemImage: "text.badge.plus", action: addAllOnScreen)
                                .disabled(!isReady)
                        }
                    }
                }
        }
        .task { await model.load() }
        .alert(addedMessage ?? "", isPresented: Binding(get: { addedMessage != nil }, set: { if !$0 { addedMessage = nil } })) {
            Button("OK", role: .cancel) {}
        }
        .sheet(item: $selected) { passage in
            WordSheetView(passage: passage, image: model.image, services: services)
                .presentationDetents([.medium, .large])
        }
    }

    private var isReady: Bool {
        if case .ready = model.state { true } else { false }
    }

    private func addAllOnScreen() {
        do {
            let added = try model.addAllOnScreen(segmenter: services.segmenter, store: services.store)
            addedMessage = added == 0 ? "All words on this screen are already saved"
                : "Added \(added) word\(added == 1 ? "" : "s") to To Learn"
        } catch {
            addedMessage = "Couldn't save: \(error.localizedDescription)"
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
