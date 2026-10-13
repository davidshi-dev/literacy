import Foundation

/// The storage the app and the keyboard share:
/// the To Learn store and the language settings.
public enum AppGroup {
    public static let id = "group.com.davidshi.literacy"

    /// The shared defaults; the process's own when the group isn't entitled.
    public static var defaults: UserDefaults { UserDefaults(suiteName: id) ?? .standard }
}
