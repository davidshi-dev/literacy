import LiteracyKit
import SwiftUI
import Translation

/// Whether the translation pack for the current pair works, proved with a test translation, with
/// the system download prompt and how-to when it doesn't. Used by Setup and Languages.
struct LanguagePackRow: View {
    let languages: LanguageSettings
    @Binding var installed: Bool
    @State private var check: PackCheck?
    @State private var downloadConfig: TranslationSession.Configuration?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch check {
            case nil:
                LabeledContent("Checking \(languages.pairName)…") { ProgressView() }
            case .working(let sample, let translation)?:
                VStack(alignment: .leading, spacing: 4) {
                    Label("\(languages.pairName) downloaded and working", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text("Test translation: \(sample) → \(translation)")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            case .missing?:
                VStack(alignment: .leading, spacing: 8) {
                    Button("Download \(languages.pairName)", systemImage: "arrow.down.circle", action: startDownload)
                    Text("""
                        Tap Download, then confirm in the sheet that appears (it's in your iPhone's \
                        language). It's a one-time download, best on Wi-Fi; after that, translation \
                        works offline. Downloaded packs are listed in Settings → Apps → Translate → \
                        Downloaded Languages.
                        """)
                        .font(.footnote).foregroundStyle(.secondary)
                    checkAgain
                }
            case .broken(let reason)?:
                VStack(alignment: .leading, spacing: 8) {
                    Label("\(languages.pairName) is downloaded, but a test translation failed", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(reason).font(.footnote).foregroundStyle(.secondary)
                    Text("Try downloading it again. If that doesn't help, delete it in Settings → Apps → Translate → Downloaded Languages, then download it here.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Download again", systemImage: "arrow.down.circle", action: startDownload)
                    checkAgain
                }
            case .unsupported?:
                Label("Your iPhone can't translate \(languages.learningName) into \(languages.nativeName)",
                      systemImage: "xmark.circle")
                    .foregroundStyle(.secondary)
            }
        }
        .task(id: languages.pair) { await refresh() }
        // Back from Settings, where the pack may have been downloaded or deleted.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await refresh() } }
        }
        .translationTask(downloadConfig) { session in
            await Self.prepare(session)
            await refresh()
        }
    }

    private var checkAgain: some View {
        Button("Check again", systemImage: "arrow.clockwise") { Task { await refresh() } }
            .font(.footnote)
    }

    private func startDownload() {
        let config = TranslationSession.Configuration(source: languages.language.locale, target: languages.native)
        if downloadConfig == config { downloadConfig?.invalidate() } else { downloadConfig = config }
    }

    /// Shows the system download prompt. `TranslationSession` isn't Sendable, but the
    /// framework hands it to a main-actor closure and its methods are nonisolated; the box
    /// moves it to a nonisolated task that is awaited inside the closure's lifetime.
    static func prepare(_ session: TranslationSession) async {
        struct Box: @unchecked Sendable { let session: TranslationSession }
        let box = Box(session: session)
        await Task.detached { try? await box.session.prepareTranslation() }.value
    }

    private func refresh() async {
        check = nil
        let translator = AppleTranslator(source: languages.language.locale, target: languages.native,
                                         sampleText: languages.language.sampleText)
        let result = await translator.checkPack()
        check = result
        if case .working = result { installed = true } else { installed = false }
    }
}
