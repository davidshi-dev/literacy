import LiteracyKit
import SwiftUI
import Translation

/// Whether the translation pack for the current pair is on the phone, with the system download
/// prompt when it isn't. Used by Setup and Languages.
struct LanguagePackRow: View {
    let languages: LanguageSettings
    @Binding var installed: Bool
    @State private var downloadConfig: TranslationSession.Configuration?

    var body: some View {
        Group {
            if installed {
                Label("\(languages.pairName) downloaded", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else {
                Button("Download \(languages.pairName)", systemImage: "arrow.down.circle", action: startDownload)
            }
        }
        .task(id: languages.pair) { await refresh() }
        .translationTask(downloadConfig) { session in
            await Self.prepare(session)
            await refresh()
        }
    }

    private func startDownload() {
        let config = TranslationSession.Configuration(source: languages.language.locale, target: languages.native)
        if downloadConfig == config { downloadConfig?.invalidate() } else { downloadConfig = config }
    }

    /// Shows the system download prompt. `TranslationSession` isn't Sendable, but the
    /// framework hands it to a main-actor closure and its methods are nonisolated; the box
    /// moves it to a nonisolated task that is awaited inside the closure's lifetime.
    private static func prepare(_ session: TranslationSession) async {
        struct Box: @unchecked Sendable { let session: TranslationSession }
        let box = Box(session: session)
        await Task.detached { try? await box.session.prepareTranslation() }.value
    }

    private func refresh() async {
        installed = await SystemTranslationCatalog()
            .availability(from: languages.language.locale, to: languages.native) == .installed
    }
}
