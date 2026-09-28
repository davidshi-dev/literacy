import AppIntents
import UniformTypeIdentifiers

/// Receives the screenshot from the user's "Translate Screen" Shortcut
/// (Take Screenshot → Translate Screenshot). See contracts/app-intent.md.
struct TranslateScreenshotIntent: AppIntent {
    static let title: LocalizedStringResource = "Translate Screenshot"
    static let description = IntentDescription("Shows a screenshot with its Chinese text translated to English.")
    static let supportedModes: IntentModes = .foreground

    @Parameter(title: "Screenshot", supportedContentTypes: [.image])
    var screenshot: IntentFile

    @MainActor
    func perform() async throws -> some IntentResult {
        CaptureRouter.shared.present(imageData: screenshot.data)
        return .result()
    }
}

struct LiteracyShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TranslateScreenshotIntent(),
                    phrases: ["Translate screen with \(.applicationName)"],
                    shortTitle: "Translate Screenshot",
                    systemImageName: "character.bubble")
    }
}
