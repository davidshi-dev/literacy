import LiteracyKit
import SwiftUI

/// Practice: what is due, then a session of cards. One tap on the main screen opens it.
/// One more tap starts the first card.
struct PracticeView: View {
    let services: AppServices
    /// False while another tab shows. The screen stays active. It reads its numbers again when the tab returns.
    let isActive: Bool
    let onClose: () -> Void
    @State private var counts: PracticeCounts?
    @State private var report: ProgressReport?
    @State private var showProgress = false
    @State private var session: PracticeSession?
    @State private var showPreferences = false
    @State private var conversation: ConversationSession?

    var body: some View {
        NavigationStack {
            Group {
                if let conversation {
                    ConversationView(session: conversation, services: services, onClose: { self.conversation = nil; Task { counts = await services.practiceCounts() } })
                } else if let session {
                    PracticeSessionView(session: session, services: services, onClose: { self.session = nil; onClose() })
                } else {
                    overview
                }
            }
            .aboveTheBar()
            .navigationTitle("Practice")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if session == nil && conversation == nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Settings", systemImage: "slider.horizontal.3") { showPreferences = true }
                    }
                }
            }
            .navigationDestination(isPresented: $showProgress) { ProgressReportView(services: services, report: report) }
            .sheet(isPresented: $showPreferences) {
                NavigationStack {
                    Form { PracticePreferencesSections(preferences: services.practicePreferences,
                                                     hasReadingAid: services.languages.language.readingAidName != nil)
                        NudgeSection(services: services) }
                        .navigationTitle("Practice settings")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showPreferences = false } } }
                }
                .onDisappear { Task { counts = await services.practiceCounts() } }
            }
        }
        .task(id: isActive) {
            guard isActive else { return }
            counts = await services.practiceCounts()
            report = await services.progressReport()   // after the counts, so the first card never waits for it
        }
    }

    @ViewBuilder private var overview: some View {
        if let counts {
            VStack(spacing: 24) {
                if report != nil || !counts.isEmpty { overviewBlock(counts) }
                Spacer()
                if counts.isEmpty {
                    ContentUnavailableView("Nothing to practise", systemImage: "checkmark.circle",
                                           description: Text("Words you capture are added to To Learn and show up here. Tap the camera, or press your Translate Screen shortcut, on any \(services.languages.learningName) text."))
                } else {
                    if counts.dueNow == 0 && counts.newLeftToday == 0 {
                        nothingDue(counts)
                    }
                    Button(counts.canLearnMore ? "Learn more new words" : "Start") { start(learnMore: counts.canLearnMore) }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                        .accessibilityIdentifier("practice-start")
                }
                Button("Talk", systemImage: "bubble.left.and.bubble.right") { conversation = services.conversationSession() }
                    .buttonStyle(.bordered).controlSize(.large)
                    .accessibilityHint("Starts a spoken conversation that uses your words. You can type your replies.")
                    .accessibilityIdentifier("practice-talk")
                Spacer()
            }
            .padding()
        } else {
            ProgressView()
        }
    }

    /// One block: this week in one line above today's counters. A tap opens the progress screen.
    /// The line is absent until the report is read.
    private func overviewBlock(_ counts: PracticeCounts) -> some View {
        Button { showProgress = true } label: {
            VStack(spacing: 16) {
                if let report {
                    HStack {
                        Text(ProgressSummary.text(for: report)).multilineTextAlignment(.leading)
                        Spacer()
                        Image(systemName: "chevron.right").accessibilityHidden(true)
                    }
                }
                if !counts.isEmpty {
                    HStack(spacing: 24) {
                        stat("\(counts.dueNow)", "due now")
                        stat("\(counts.newLeftToday)", "new left today")
                        stat("\(counts.practisedToday)", "practised today")
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding().background(.thinMaterial, in: .rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens your progress")
        .accessibilityIdentifier("practice-overview")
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
