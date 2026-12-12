import AVFoundation
import LiteracyKit
import SwiftUI

/// 013 Story 1: a spoken conversation with a tutor. An adapter over `ConversationSession`: it speaks the tutor's line,
/// opens the microphone through the session's turn loop, and draws the state. Typing and the buttons always work.
@MainActor private final class SessionBox {
    private var made: ConversationSession?
    func session(_ services: AppServices) -> ConversationSession {
        if let made { return made }
        let new = services.conversationSession()
        made = new
        return new
    }
}

struct ConversationView: View {
    /// Made once per presentation, on first use: a parent's redraw re-runs the init, but `@State` keeps the first box (#166).
    @State private var box = SessionBox()
    private var session: ConversationSession { box.session(services) }
    let services: AppServices
    let onClose: () -> Void
    /// A word the talk is about (from the word sheet); in To Learn.
    var focus: String?
    @State private var reply = ""
    @State private var micDenied = false
    /// Lines handed to the voice (the stand-in does not voice them); the mic-off note carries it for the flow.
    @State private var spokenCount = 0
    @State private var started = false
    @State private var beginTask: Task<Void, Never>?
    @State private var topic = ""

    init(services: AppServices, onClose: @escaping () -> Void, focus: String? = nil) {
        self.services = services
        self.onClose = onClose
        self.focus = focus
    }

    private var tutorLines: Int { session.lines.filter(\.fromTutor).count }
    /// The tutor's text is hidden until "Show text", unless there is no voice to hear it with.
    private var textVisible: Bool { session.textShown || !services.speaker.canSpeak(services.languages.language) }

    var body: some View {
        Group { if session.finished { ConversationSummaryView(session: session, onClose: onClose) } else if started { talk } else { setup } }
            .navigationTitle("Conversation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { if !session.finished { Button("Done") { close() }.accessibilityIdentifier("conversation-done") } } }
            .task(id: "\(tutorLines) \(session.finished)") {
                guard started, !session.finished else { return }
                await session.takeTurn(speak: speak, listener: micDenied ? RefusedSpeechListener() : services.conversationListener)
            }
            .onChange(of: session.finished) { _, over in if over { services.speaker.stop(); beginTask?.cancel() } }
            .onDisappear { beginTask?.cancel(); services.speaker.stop() }
    }

    /// Before the talk: an optional topic. Microphone permission is asked when it starts.
    private var setup: some View {
        Form {
            TextField("Topic (optional, the tutor picks if empty)", text: $topic, axis: .vertical)
                .accessibilityIdentifier("conversation-topic")
            Button("Start") { begin() }.accessibilityIdentifier("conversation-start")
        }
    }

    /// Speech recognition needs no permission of its own: `SpeechAnalyzer` is gated by the microphone alone.
    private func begin() {
        started = true
        beginTask = Task {
            micDenied = services.conversationIsStandIn ? services.conversationMicRefused : !(await AVAudioApplication.requestRecordPermission())
            await session.start(topic: topic, focus: focus)
        }
    }

    private var talk: some View {
        VStack(spacing: 12) {
            progress
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(session.lines.enumerated()), id: \.offset) { _, line in bubble(line) }
                    ForEach(session.done) { item in doneRow(item) }
                    ForEach(session.offered, id: \.self) { word in
                        Button("Add \(word) to To Learn") { Task { await session.add(word) } }
                            .buttonStyle(.bordered)
                    }
                    if session.busy { ProgressView().accessibilityLabel("The tutor is thinking") }
                    if session.failed {
                        Label("The tutor could not answer. What is above stays. Try again by replying.", systemImage: "exclamationmark.triangle")
                            .font(.footnote).accessibilityIdentifier("conversation-failed")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .defaultScrollAnchor(.bottom)   // the newest line and its Undo stay in view as the talk grows
            status
            controls
            replyField
        }
        .padding()
    }

    /// Elapsed against the target; reaching it does not end the talk.
    private var progress: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            ProgressView(value: session.progress(at: context.date)) {
                Text("Target \(session.targetMinutes) minutes").font(.footnote)
            }
            .accessibilityIdentifier("conversation-progress")
        }
    }

    @ViewBuilder private func bubble(_ line: ConversationSession.Line) -> some View {
        VStack(alignment: line.fromTutor ? .leading : .trailing, spacing: 2) {
            if line.fromTutor && !textVisible {
                Label("The tutor spoke. Tap Show text to read it.", systemImage: "speaker.wave.2").foregroundStyle(.secondary)
            } else {
                Text(line.text).font(.title3)
                if services.languages.language.readingAidName != nil { ReadingAid(text: line.text, services: services) }
            }
        }
        .frame(maxWidth: .infinity, alignment: line.fromTutor ? .leading : .trailing)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(line.fromTutor ? "conversation-tutor" : "conversation-user")
    }

    private func doneRow(_ item: ConversationSession.Done) -> some View {
        HStack {
            Text(Self.text(item.command)).accessibilityIdentifier("conversation-done-row")
            Button("Undo") { Task { await session.undo(item) } }.accessibilityLabel("Undo \(Self.text(item.command))").buttonStyle(.bordered).accessibilityIdentifier("conversation-undo")
        }
    }

    private static func text(_ c: ConversationSession.Command) -> String {
        switch c {
        case .slower: "Slower"
        case .showText: "Showing the text"
        case .end: ""   // never shown: ending opens the summary
        case .addWord(let w): "Added \(w)"
        }
    }

    @ViewBuilder private var status: some View {
        if micDenied {
            Label("The microphone is off. Type your replies, or allow it in Settings.", systemImage: "mic.slash")
                .font(.footnote).accessibilityIdentifier("conversation-mic-off").accessibilityValue(services.conversationIsStandIn ? "spoken \(spokenCount)" : "")
        } else if session.listening {
            Label("Listening. Speak, or type below.", systemImage: "mic.fill").font(.footnote)
                .accessibilityIdentifier("conversation-listening")
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 4) {
            ViewThatFits {
                buttons
                VStack { buttons }
            }
            if session.slower || session.textShown {
                Text("Greyed out buttons are already on. Undo them above.")
                    .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var buttons: some View {
        HStack {
            Button("Slower") { session.run(.slower) }.disabled(session.slower)
            Button("Show text") { session.run(.showText) }.disabled(session.textShown)
            Button("End", role: .destructive) { session.run(.end) }
        }
        .buttonStyle(.bordered)
    }

    private var replyField: some View {
        ViewThatFits {
            HStack { replyInput; sendButton }
            VStack { replyInput; sendButton }
        }
    }

    private var replyInput: some View {
        TextField("Type your reply", text: $reply)
            .textFieldStyle(.roundedBorder)
            .submitLabel(.send)
            .onSubmit(send)
            .accessibilityIdentifier("conversation-field")
    }

    private var sendButton: some View {
        Button("Send", action: send).disabled(session.busy || reply.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityIdentifier("conversation-send")
    }

    private func send() {
        let text = reply.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, !session.busy else { return }
        reply = ""
        Task { await session.send(text) }
    }

    private func close() {
        if started { session.run(.end) } else { onClose() }   // the summary saves the answers when it closes
    }

    /// Says the tutor's line and returns when it stops (or at once with no voice or in the stand-in).
    private func speak(_ text: String) async {
        let speaker = services.speaker, language = services.languages.language
        spokenCount += 1
        guard !services.conversationIsStandIn, speaker.canSpeak(language) else { return }
        speaker.toggle(text, id: "conversation", in: language, rate: session.speechRate)
        for _ in 0..<600 where speaker.speakingID == "conversation" {
            if (try? await Task.sleep(for: .milliseconds(100))) == nil { speaker.stop(); return }
        }
    }
}

/// The reading aid (pinyin) under a line (also a practice hint's second tap), looked up off the main actor.
struct ReadingAid: View {
    let text: String
    var except: String?
    let services: AppServices
    @State private var aid = ""

    var body: some View {
        Text(aid).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            .task(id: text) {
                let language = services.languages.language
                aid = await Task.detached { language.readingAid(of: text, except: except) ?? "" }.value
            }
    }
}

extension AppServices {
    /// A conversation, about one word if given: the builder the word sheet, a word's detail and the daily reminder share.
    func talkView(word: String?, close: @escaping () -> Void) -> AnyView {
        AnyView(ConversationView(services: self, onClose: close, focus: word))
    }
}
