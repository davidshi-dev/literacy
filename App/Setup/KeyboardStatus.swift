import Foundation

/// Whether the Chinese (Simplified) keyboard is added in Settings. iOS does not say if Full Access is on, so the
/// screen only explains that step.
enum KeyboardStatus {
    static var isEnabled: Bool {
        let keyboards = UserDefaults.standard.stringArray(forKey: "AppleKeyboards") ?? []
        return keyboards.contains { $0.hasPrefix(Bundle.main.bundleIdentifier ?? "com.davidshi.literacy") }
    }
}
