import Foundation

/// "0.1.0 (1)" — shared by Feedback reports and telemetry (006-error-and-feature-reports, 007-telemetry-logging).
public enum AppVersion {
    public static var current: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
    }
}
