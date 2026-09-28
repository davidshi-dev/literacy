import LiteracyKit
import SwiftUI
import Translation

/// One-time steps: build the Shortcut, bind it to a trigger, download the language pack.
/// iOS can't report Shortcut state, so those two steps are ticked by the user.
struct SetupView: View {
    let onDone: () -> Void
    @AppStorage("setup.shortcutCreated") private var shortcutCreated = false
    @AppStorage("setup.triggerAssigned") private var triggerAssigned = false
    @State private var packInstalled = false
    @State private var downloadConfig: TranslationSession.Configuration?
    #if DEBUG
    @State private var benchmark = ""
    #endif
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Press one button on any screen with Chinese to see it in English and save words to learn.")
                }
                Section {
                    step(done: shortcutCreated, title: "1. Create the “Translate Screen” shortcut") {
                        Text("In Shortcuts, tap +, add **Take Screenshot**, then add literacy's **Translate Screenshot** and set its Screenshot to the result of the first action. Name it “Translate Screen”.")
                        Button("Open Shortcuts") { openURL(URL(string: "shortcuts://")!) }
                        Toggle("I've created it", isOn: $shortcutCreated)
                    }
                    step(done: triggerAssigned, title: "2. Put it on a button") {
                        Text("**Action button**: Settings → Action Button → Shortcut → Translate Screen.\n**Or Back Tap**: Settings → Accessibility → Touch → Back Tap → Double Tap → Translate Screen.")
                        Button("Open Settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
                        Toggle("I've assigned it", isOn: $triggerAssigned)
                    }
                    step(done: packInstalled, title: "3. Download Chinese → English") {
                        Text("Translation runs on your iPhone, so it works offline once downloaded.")
                        if !packInstalled {
                            Button("Download") { startDownload() }
                        }
                    }
                }
                #if DEBUG
                Section("Debug") {
                    Button("Run translation benchmark") {
                        benchmark = "Running…"
                        Task {
                            benchmark = await TranslationBenchmark.run()
                            Diagnostics.append("benchmark\n" + benchmark)
                        }
                    }
                    if !benchmark.isEmpty {
                        Text(benchmark).font(.footnote.monospaced()).textSelection(.enabled)
                    }
                }
                #endif
            }
            .navigationTitle("Set up literacy")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done", action: onDone) }
            }
        }
        .task { await refreshPack() }
        .translationTask(downloadConfig) { session in
            await Self.prepare(session)
            await refreshPack()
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

    private func startDownload() {
        let config = TranslationSession.Configuration(source: Locale.Language(identifier: "zh-Hans"),
                                                      target: Locale.Language(identifier: "en"))
        if downloadConfig == config { downloadConfig?.invalidate() } else { downloadConfig = config }
    }

    /// Shows the system download prompt. `TranslationSession` isn't Sendable, but the
    /// framework hands it to a main-actor closure and its methods are nonisolated; the box
    /// moves it to a nonisolated task that is awaited inside the closure's lifetime.
    private static func prepare(_ session: TranslationSession) async {
        struct Box: @unchecked Sendable { let session: TranslationSession }
        let box = Box(session: session)
        await Task.detached { try? await box.session.prepareTranslation() }.value
    }

    private func refreshPack() async {
        packInstalled = await AppleTranslator().availability() == .installed
    }
}
