import Foundation

/// "0.1.0 (1)" — shared by Feedback reports and telemetry (specs 006, 007).
enum AppVersion {
    static var current: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
    }
}
