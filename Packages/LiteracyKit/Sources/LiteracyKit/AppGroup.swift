import Foundation

/// Storage the app and its extensions share: the To Learn store, settings, learned choices and telemetry.
public enum AppGroup {
    public static let id = "group.com.davidshi.literacy"

    /// The shared folder. Nil if the group is not entitled.
    public static var container: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) }

    /// The shared defaults. The process's own defaults if the group is not entitled.
    public static var defaults: UserDefaults { UserDefaults(suiteName: id) ?? .standard }
}
