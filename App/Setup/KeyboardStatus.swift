import Foundation

/// Whether the Chinese (Simplified) keyboard has been added in Settings. iOS doesn't say whether Full Access is on, so that step is only explained.
enum KeyboardStatus {
    static var isEnabled: Bool {
        let keyboards = UserDefaults.standard.stringArray(forKey: "AppleKeyboards") ?? []
        return keyboards.contains { $0.hasPrefix(Bundle.main.bundleIdentifier ?? "com.davidshi.literacy") }
    }
}
