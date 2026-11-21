import Foundation

/// "0.1.0 (1)". Reports and telemetry use it (006, 007).
public enum AppVersion {
    public static var current: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
    }
}
