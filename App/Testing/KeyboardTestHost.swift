#if DEBUG
import LiteracyKit
import SwiftUI
import UIKit

/// One text field that always asks for the Chinese (Simplified) keyboard. The keyboard simulator tests
/// (`UITests/KeyboardFlowsUITests`) use it instead of Safari: nothing else on screen, no keyboard switching, and the
/// field text shown below for the tests to read. Launch with `-keyboard-test-host`. Not in a release build.
struct KeyboardTestHost: View {
    static let launchArgument = "-keyboard-test-host"
    @State private var text = ""
    /// Bumped by Reset. A new field replaces the old one, which the keyboard sees as another document.
    @State private var generation = 0
    @State private var showLearned = false
    /// `keyboardSession` events the keyboard wrote to the group's telemetry, read when the button is tapped.
    @State private var sessions = 0
    @State private var since = Date.distantPast
    /// The newest one's `shown/used`.
    @State private var latest = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForcedKeyboardField(text: $text)
                .id(generation)
                .frame(height: 44)
            Text(text.isEmpty ? " " : text)
                .accessibilityIdentifier("host-text")
                .accessibilityLabel(text)
                .font(.title2)
            Button("Dismiss keyboard") {
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            }
            .accessibilityIdentifier("host-dismiss")
            // Lets the flows share one launch: an empty, focused field replaces the old one.
            Button("Reset") {
                text = ""
                generation += 1
            }
            .accessibilityIdentifier("host-reset")
            // The setup button that forgets learned choices, in a sheet so it reads the folder when it opens.
            Button("Learned choices") { showLearned = true }
                .accessibilityIdentifier("host-learned")
            // 007 Story 7: how many keyboard sessions the keyboard has recorded.
            Button("Sessions: \(sessions) \(latest)") {
                let found = ((try? TelemetryStore.group.list(TelemetryUsageEntry.self)) ?? []).filter { $0.name == UsageEvents.keyboardSession.name && $0.createdAt >= since }
                sessions = found.count
                func number(_ key: String) -> Int {
                    if case .number(let value)? = found.first?.values[key] { return Int(value) }
                    return -1
                }
                latest = "shown \(number("shown")) used \(number("used"))"   // `usage()` is newest first
            }
            .accessibilityIdentifier("host-sessions")
            // Sessions are counted from here on: an earlier session's write that lands late is stamped earlier.
            Button("Count from now") { since = .now }
                .accessibilityIdentifier("host-mark")
            // What the system offers, so a test that gets another keyboard reports which ones exist.
            Text(Self.modes)
                .font(.caption2).foregroundStyle(.secondary)
                .accessibilityIdentifier("host-modes")
            Spacer()
        }
        .padding()
        .sheet(isPresented: $showLearned) {
            List { ClearLearnedChoicesRow() }
                .overlay(alignment: .bottom) {
                    Button("Close") { showLearned = false }.accessibilityIdentifier("learned-close").padding()
                }
        }
    }
}

extension KeyboardTestHost {
    /// The input mode of this app's keyboard. Apple's Chinese keyboards share its language. A keyboard from an
    /// extension has a `UIKeyboardExtensionInputMode`. The simulator for these tests has only this extension.
    static var ourMode: UITextInputMode? {
        UITextInputMode.activeInputModes.first { String(describing: type(of: $0)).contains("ExtensionInputMode") }
    }

    static var modes: String {
        UITextInputMode.activeInputModes.map { "\($0.primaryLanguage ?? "?"): \(String(describing: type(of: $0)))" }.joined(separator: " | ")
    }
}

/// A text field whose keyboard is the Chinese (Simplified) one: the input mode is chosen by the field, which
/// is the public way for an app to ask for a particular keyboard.
private struct ForcedKeyboardField: UIViewRepresentable {
    @Binding var text: String

    func makeUIView(context: Context) -> UITextField {
        let field = ForcedField()
        field.placeholder = "Type here"
        field.borderStyle = .roundedRect
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.accessibilityIdentifier = "host-field"
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        if field.text != text { field.text = text }
    }

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    @MainActor final class Coordinator: NSObject {
        var text: Binding<String>
        init(text: Binding<String>) { self.text = text }
        @objc func changed(_ field: UITextField) { text.wrappedValue = field.text ?? "" }
    }

    private final class ForcedField: UITextField {
        /// Focused when on screen, so the keyboard is up without a tap.
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { DispatchQueue.main.async { [weak self] in self?.becomeFirstResponder() } }
        }

        override var textInputMode: UITextInputMode? {
            KeyboardTestHost.ourMode ?? super.textInputMode
        }
    }
}
#endif
