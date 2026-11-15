import LiteracyKit
import SwiftUI
import Translation

/// One-time steps: build the Shortcut, bind it to a trigger, download the language pack.
/// iOS can't report Shortcut state, so those two steps are ticked by the user.
struct SetupView: View {
    let services: AppServices
    private var languages: LanguageSettings { services.languages }
    private var wordSettings: WordOfTheHourSettings { services.wordOfTheHourSettings }
    /// The waking hours changed (017-daily-word).
    let onWordHoursChange: () -> Void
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
                Section("Photos") {
                    Text("**Camera**: tap the camera button at the bottom of the list, then tap it again to photograph any \(languages.learningName) text. iPhone asks for camera access the first time. Photos are never saved.")
                    Text("**Action button**: Settings → Action Button → Shortcut → choose Literacy's “Translate Photo”: one press counts down 3, 2, 1, photographs what the camera sees and shows its translation.")
                    Text("**Sharing**: in Photos, Safari, Files or any app, tap Share and choose Literacy to translate images, PDFs, selected text or a web page. Open Literacy once first so it can share your list.")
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
                    step(done: keyboardEnabled, title: "4. Add the Chinese (Simplified) keyboard") {
                        Text("Type pinyin to write \(languages.learningName); hold the space bar to look a word up by its \(languages.nativeName) meaning. Settings → General → Keyboard → Keyboards → Add New Keyboard → Chinese (Simplified), then open it and turn on **Allow Full Access**.")
                        Text("Full Access is required: the keyboard uses it to save the words you insert into your To Learn list and to read your language settings. Nothing you type leaves your iPhone.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Toggle("Haptic feedback when typing", isOn: $keyHaptics)
                        ClearLearnedChoicesRow()
                        Button("Open Settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
                    }
                }
                Section {
                    Text("Practice turns your To Learn words into short sessions of cards. Choose which cards you want and how much to do.")
                }
                PracticePreferencesSections(preferences: PracticePreferences(defaults: AppGroup.defaults),
                                           hasReadingAid: languages.language.readingAidName != nil)
                WordOfTheHourSections(settings: wordSettings, hoursChanged: onWordHoursChange)
                Section {
                    NavigationLink("Block apps until you practise") { GateSetupView(services: services) }
                        .accessibilityIdentifier("gate-setup-link")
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
