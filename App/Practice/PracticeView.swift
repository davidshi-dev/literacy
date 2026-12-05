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
    @State private var gate: (today: GateTally, week: GateTally)?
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
            gate = await services.gateTallies()
            report = await services.progressReport()   // after the counts, so the first card never waits for it
        }
    }

    @ViewBuilder private var overview: some View {
        if let counts {
            VStack(spacing: 24) {
                summaryLine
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
                Button("Talk", systemImage: "bubble.left.and.bubble.right") { conversation = services.conversationSession() }
                    .buttonStyle(.bordered).controlSize(.large)
                    .accessibilityHint("Starts a spoken conversation that uses your words. You can type your replies.")
                    .accessibilityIdentifier("practice-talk")
                if let gate { gateNumbers(gate) }
                Spacer()
            }
            .padding()
        } else {
            ProgressView()
        }
    }

    /// This week in one line. A tap opens the progress screen. The line is absent until the report is read.
    @ViewBuilder private var summaryLine: some View {
        if let report {
            Button { showProgress = true } label: {
                HStack {
                    Text(ProgressSummary.text(for: report)).multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: "chevron.right").accessibilityHidden(true)
                }
                .padding().background(.thinMaterial, in: .rect(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens your progress")
            .accessibilityIdentifier("practice-summary")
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

    /// The gates passed and cards answered on the blocking screen.
    private func gateNumbers(_ gate: (today: GateTally, week: GateTally)) -> some View {
        VStack(spacing: 8) {
            Text("App gate").font(.headline)
            Grid(horizontalSpacing: 24, verticalSpacing: 4) {
                GridRow {
                    Text("")
                    Text("Gates passed").font(.caption).foregroundStyle(.secondary)
                    Text("Cards answered").font(.caption).foregroundStyle(.secondary)
                }
                GridRow {
                    Text("Today").font(.caption).foregroundStyle(.secondary)
                    Text("\(gate.today.passes)").font(.title.bold())
                    Text("\(gate.today.answered)").font(.title.bold())
                }
                GridRow {
                    Text("This week").font(.caption).foregroundStyle(.secondary)
                    Text("\(gate.week.passes)").font(.title.bold())
                    Text("\(gate.week.answered)").font(.title.bold())
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("App gate. Today \(Self.spoken(gate.today)). This week \(Self.spoken(gate.week)).")
        .accessibilityIdentifier("practice-gate-counts")
    }

    private static func spoken(_ p: GateTally) -> String {
        "\(p.passes) \(p.passes == 1 ? "gate" : "gates") passed, \(p.answered) \(p.answered == 1 ? "card" : "cards") answered"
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
