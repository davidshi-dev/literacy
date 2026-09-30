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
                        Text("In Shortcuts, tap +, add **Take Screenshot**, then add literacy's **Translate Screenshot** and set its Screenshot to the result of the first action. Name it “Translate Screen”.")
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
                }
                Section("Photos") {
                    Text("**Camera**: tap the camera button at the bottom of the list, then tap it again to photograph any \(languages.learningName) text. iPhone asks for camera access the first time. Photos are never saved.")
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
            .navigationTitle("Set up literacy")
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
