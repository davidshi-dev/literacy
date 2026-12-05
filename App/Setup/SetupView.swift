import LiteracyKit
import SwiftUI
import Translation

/// Steps that tick themselves (language pack, keyboard), one link each. iOS cannot report Shortcut state, so that step never ticks.
struct SetupView: View {
    let services: AppServices
    private var languages: LanguageSettings { services.languages }
    private var wordSettings: WordOfTheHourSettings { services.wordOfTheHourSettings }
    let onWordHoursChange: () -> Void
    let onDone: () -> Void
    @State private var packInstalled = false
    @State private var keyboardEnabled = KeyboardStatus.isEnabled
    @AppStorage(KeyboardSettingsStore.hapticsKey, store: AppGroup.defaults) private var keyHaptics = true
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            List {
                Section("Steps") {
                    step(done: nil, title: "Add the “Translate Screen” shortcut and put it on the Action button") {
                        Text("New shortcut → Take Screenshot → Translate Screenshot")
                            .font(.footnote).foregroundStyle(.secondary)
                        Button("Open Shortcuts") { openURL(URL(string: "shortcuts://")!) }
                    }
                    step(done: packInstalled, title: "Download the \(languages.pairName) language pack") {
                        LanguagePackRow(languages: languages, installed: $packInstalled)
                    }
                    step(done: keyboardEnabled, title: "Add the Chinese (Simplified) keyboard with Full Access") {
                        Text("Full Access lets the keyboard look words up and save them to your To Learn list. The keyboard sends nothing you type.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Button("Open Settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
                    }
                }
                Section("Settings") {
                    Toggle("Haptic feedback when typing", isOn: $keyHaptics)
                    ClearLearnedChoicesRow()
                }
                Section {
                    Text("Practice turns your To Learn words into short sessions of cards. Choose which cards you want and how much to do.")
                }
                PracticePreferencesSections(preferences: PracticePreferences(defaults: AppGroup.defaults),
                                           hasReadingAid: languages.language.readingAidName != nil)
                WordOfTheHourSections(settings: wordSettings, hoursChanged: onWordHoursChange)
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { keyboardEnabled = KeyboardStatus.isEnabled }
            }
            .navigationTitle("Set up Literacy")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { services.events.record(UsageEvents.setupCompleted.name); onDone() } }
            }
        }
    }

    private func step(done: Bool?, title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: done == nil ? "arrow.right.circle" : done! ? "checkmark.circle.fill" : "circle")
                .font(.headline)
                .foregroundStyle(done == true ? .green : .primary)
            content()
        }
        .padding(.vertical, 4)
    }
}
