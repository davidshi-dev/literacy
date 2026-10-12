import AppIntents

/// Opens the app on the camera (002-viewing-capture FR-019), for a Shortcut on the Action button.
struct OpenCameraIntent: AppIntent {
    static let title: LocalizedStringResource = "Translate Photo"
    static let description = IntentDescription("Photographs the text in front of the camera and opens its translation, with no further taps.")
    static let supportedModes: IntentModes = .foreground

    @MainActor
    func perform() async throws -> some IntentResult {
        CaptureRouter.shared.openCamera(autoShutter: true)
        return .result()
    }
}
