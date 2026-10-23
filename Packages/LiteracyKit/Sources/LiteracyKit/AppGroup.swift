import Foundation

/// The storage the app and its extensions share: the To Learn store, the settings, the keyboard's learned choices
/// and the extensions' telemetry.
public enum AppGroup {
    public static let id = "group.com.davidshi.literacy"

    /// The shared folder; nil when the group isn't entitled (each caller picks its own fallback).
    public static var container: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) }

    /// The shared defaults; the process's own when the group isn't entitled.
    public static var defaults: UserDefaults { UserDefaults(suiteName: id) ?? .standard }
}
