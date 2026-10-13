import Foundation
import Testing
@testable import LiteracyKit

/// 004-keyboard-translate-and-capture FR-027.
struct KeyboardSettingsStoreTests {
    @Test func hapticsAreOnUntilTurnedOffAndTheChoiceIsKept() {
        let suite = "KeyboardSettingsStoreTests.\(UUID().uuidString)"
        let store = KeyboardSettingsStore(defaults: UserDefaults(suiteName: suite)!)
        #expect(store.haptics)
        store.haptics = false
        #expect(!KeyboardSettingsStore(defaults: UserDefaults(suiteName: suite)!).haptics)
    }
}
