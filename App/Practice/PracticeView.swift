import LiteracyKit
import SwiftUI

/// Practice: what is due, then a session of cards (011-word-practice). One tap from the main screen opens it and
/// one more starts the first card.
struct PracticeView: View {
    let services: AppServices
    let onClose: () -> Void
    @State private var counts: PracticeCounts?
    @State private var session: PracticeSession?
    @State private var showPreferences = false

    var body: some View {
        NavigationStack {
            Group {
                if let session {
                    PracticeSessionView(session: session, services: services, onClose: onClose)
                } else {
                    overview
                }
            }
            .navigationTitle("Practice")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if session == nil {
                    ToolbarItem(placement: .topBarLeading) { Button("Close", action: onClose) }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Settings", systemImage: "slider.horizontal.3") { showPreferences = true }
                    }
                }
            }
            .sheet(isPresented: $showPreferences) {
                NavigationStack {
                    Form { PracticePreferencesSections(preferences: services.practicePreferences,
                                                     hasReadingAid: services.languages.language.readingAidName != nil) }
                        .navigationTitle("Practice settings")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showPreferences = false } } }
                }
                .onDisappear { Task { counts = await services.practiceCounts() } }
            }
        }
        .task { counts = await services.practiceCounts() }
    }

    @ViewBuilder private var overview: some View {
        if let counts {
            VStack(spacing: 24) {
                Spacer()
                if counts.isEmpty {
                    ContentUnavailableView("Nothing to practise", systemImage: "checkmark.circle",
                                           description: Text("Words you capture are added to To Learn and show up here. Tap the camera, or press your Translate Screen shortcut, on any \(services.languages.learningName) text."))
                } else {
                    numbers(counts)
                    if counts.dueNow == 0 && counts.newLeftToday == 0 {
                        nothingDue(counts)
                    }
                    Button(counts.canLearnMore ? "Learn more new words" : "Start") { start(learnMore: counts.canLearnMore) }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                        .accessibilityIdentifier("practice-start")
                }
                Spacer()
            }
            .padding()
        } else {
            ProgressView()
        }
    }

    private func numbers(_ counts: PracticeCounts) -> some View {
        HStack(spacing: 24) {
            stat("\(counts.dueNow)", "due now")
            stat("\(counts.newLeftToday)", "new left today")
            stat("\(counts.practisedToday)", "practised today")
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("practice-counts")
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack {
            Text(value).font(.largeTitle.bold())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func nothingDue(_ counts: PracticeCounts) -> some View {
        VStack(spacing: 4) {
            Text("Nothing is due right now.").font(.headline)
            if let next = counts.nextDueAt {
                Text("The next word is due \(next, format: .relative(presentation: .named)).")
                    .foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.center)
    }

    private func start(learnMore: Bool) {
        let session = services.practiceSession(learnMore: learnMore)
        self.session = session
        Task { await session.start() }
    }
}
