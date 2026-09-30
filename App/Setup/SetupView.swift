import LiteracyKit
import SwiftUI
import Translation

/// One-time steps: build the Shortcut, bind it to a trigger, download the language pack.
/// iOS can't report Shortcut state, so those two steps are ticked by the user.
struct SetupView: View {
    let languages: LanguageSettings
    let onDone: () -> Void
    @AppStorage("setup.shortcutCreated") private var shortcutCreated = false
    @AppStorage("setup.triggerAssigned") private var triggerAssigned = false
    @State private var packInstalled = false
    @State private var keyboardEnabled = KeyboardStatus.isEnabled
    @AppStorage(KeyboardSettingsStore.hapticsKey, store: AppGroup.defaults) private var keyHaptics = true
    @Environment(\.scenePhase) private var scenePhase
    @State private var benchmark = ""
    @AppStorage(DebugMode.key) private var debugMode = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Press one button on any screen with \(languages.learningName) to see it in \(languages.nativeName) and save words to learn. Change languages any time from More → Languages.")
                }
                Section {
                    step(done: shortcutCreated, title: "1. Create the “Translate Screen” shortcut") {
                        Text("In Shortcuts, tap +, add **Take Screenshot**, then add Literacy's **Translate Screenshot** and set its Screenshot to the result of the first action. Name it “Translate Screen”.")
                        Button("Open Shortcuts") { openURL(URL(string: "shortcuts://")!) }
                        Toggle("I've created it", isOn: $shortcutCreated)
                    }
                    step(done: triggerAssigned, title: "2. Put it on a button") {
                        Text("**Action button**: Settings → Action Button → Shortcut → Translate Screen.")
                        Button("Open Settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
                        Toggle("I've assigned it", isOn: $triggerAssigned)
                    }
                    step(done: packInstalled, title: "3. Download the \(languages.pairName) language pack") {
                        Text("Translation runs on your iPhone, so it needs this language pack. Without it you'll see the original text only.")
                        LanguagePackRow(languages: languages, installed: $packInstalled)
                    }
                    step(done: keyboardEnabled, title: "4. Add the Literacy keyboard") {
                        Text("Type a word or sentence in \(languages.nativeName) and tap the \(languages.learningName) suggestion. Settings → General → Keyboard → Keyboards → Add New Keyboard → Literacy, then open it and turn on **Allow Full Access**.")
                        Text("Full Access lets the keyboard save the words you insert into your To Learn list. Nothing you type leaves your iPhone. Without it the keyboard still suggests words, but saves none.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Toggle("Haptic feedback when typing", isOn: $keyHaptics)
                        Button("Open Settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
                    }
                }
                if debugMode {
                Section("Debug") {
                    Button("Run translation benchmark") {
                        benchmark = "Running…"
                        Task { benchmark = await TranslationBenchmark.runAndRecord(languages: languages) }
                    }
                    if !benchmark.isEmpty {
                        Text(benchmark).font(.footnote.monospaced()).textSelection(.enabled)
                    }
                }
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { keyboardEnabled = KeyboardStatus.isEnabled }
            }
            .navigationTitle("Set up Literacy")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done", action: onDone) }
            }
        }
    }

    private func step(done: Bool, title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: done ? "checkmark.circle.fill" : "circle")
                .font(.headline)
                .foregroundStyle(done ? .green : .primary)
            content()
        }
        .padding(.vertical, 4)
    }
}
