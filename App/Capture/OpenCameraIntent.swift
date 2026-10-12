import AppIntents

/// Opens the app on the camera (002-viewing-capture FR-019), for a Shortcut on the Action button.
struct OpenCameraIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Camera"
    static let description = IntentDescription("Opens literacy's camera, ready to photograph text you want to read.")
    static let supportedModes: IntentModes = .foreground

    @MainActor
    func perform() async throws -> some IntentResult {
        CaptureRouter.shared.openCamera()
        return .result()
    }
}
