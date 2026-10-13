import AppIntents
import UniformTypeIdentifiers

/// Receives the screenshot from the user's "Translate Screen" Shortcut
/// (Take Screenshot → Translate Screenshot). See contracts/app-intent.md.
struct TranslateScreenshotIntent: AppIntent {
    static let title: LocalizedStringResource = "Translate Screenshot"
    static let description = IntentDescription("Shows a screenshot with the text you are learning translated into your language.")
    static let supportedModes: IntentModes = .foreground

    // Connects to the previous action's output, so "Take Screenshot → Translate Screenshot"
    // needs no manual variable wiring.
    @Parameter(title: "Screenshot", supportedContentTypes: [.image],
               inputConnectionBehavior: .connectToPreviousIntentResult)
    var screenshot: IntentFile

    static var parameterSummary: some ParameterSummary {
        Summary("Translate \(\.$screenshot)")
    }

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
        AppShortcut(intent: OpenCameraIntent(),
                    phrases: ["Translate a photo with \(.applicationName)"],
                    shortTitle: "Translate Photo",
                    systemImageName: "camera")
    }
}
