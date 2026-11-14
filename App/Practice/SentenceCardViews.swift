import LiteracyKit
import SwiftUI

/// The write-a-sentence, write-in-the-reading-aid and translate cards (011 Story 10): the user types a sentence, the phone's
/// language model comments on it, and the user grades it "Forgot" or "Knew" without waiting for the comment.
/// The session holds all of it; this draws it and forwards taps. There is no Hint on these cards.
struct SentenceCard: View {
    let session: PracticeSession
    let card: Card
    let services: AppServices
    @State private var typed = ""

    private var language: any LearningLanguage { services.languages.language }
    private var isReadingAid: Bool { card.kind == .writeSentenceReading }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            prompt
            if let submitted = session.submitted {
                Divider()
                labelled("Your sentence", submitted.typed, id: "practice-your-sentence")
                if let original = submitted.original { labelled("Original", original, id: "practice-original") }
                if let comment = session.comment { CommentBlock(state: comment) }
                #if DEBUG
                CommentTimeProbe(latency: session.commentLatency)
                #endif
                GradeButtons(session: session)
            } else {
                field
                Button("Submit", action: submit)
                    .buttonStyle(.borderedProminent).controlSize(.large).frame(maxWidth: .infinity)
                    .disabled(typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityHint(typed.isEmpty ? "Type a sentence first" : "Asks the phone's language model for a comment")
                    .accessibilityIdentifier("practice-submit")
            }
        }
    }

    @ViewBuilder private var prompt: some View {
        if case .translate(let translation, _) = card.sentence {
            Text(translation).font(.title3).accessibilityIdentifier("practice-translate-prompt")
            Text("Write it in \(language.displayName).").foregroundStyle(.secondary)
        } else {
            Text(card.word.text).font(.largeTitle).frame(maxWidth: .infinity).accessibilityIdentifier("practice-word")
            if isReadingAid {
                Text("Write a sentence with this word in \(language.readingAidName ?? "its reading"), tones optional.")
                    .foregroundStyle(.secondary)
            } else {
                Text("Write a sentence with this word.").foregroundStyle(.secondary)
            }
        }
    }

    private var field: some View {
        TextField(isReadingAid ? "Your sentence in \(language.readingAidName ?? "its reading")" : "Your sentence",
                  text: $typed, axis: .vertical)
            .lineLimit(2...6).textFieldStyle(.roundedBorder).font(.title3)
            .textInputAutocapitalization(isReadingAid ? .never : .sentences).autocorrectionDisabled()
            .accessibilityIdentifier("practice-sentence-field")
    }

    private func labelled(_ title: String, _ text: String, id: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.footnote).foregroundStyle(.secondary)
            Text(text).font(.title3).accessibilityIdentifier(id)
        }
        .accessibilityElement(children: .combine)
    }

    private func submit() {
        let text = typed
        Task { await session.submit(sentence: text) }
    }
}

/// The Forgot and Knew pair under a revealed or submitted card: grade it, then go to the next.
struct GradeButtons: View {
    let session: PracticeSession

    var body: some View {
        HStack {
            Button("Forgot") { grade(false) }.buttonStyle(.bordered).tint(.red)
                .accessibilityIdentifier("practice-forgot")
            Button("Knew") { grade(true) }.buttonStyle(.borderedProminent)
                .accessibilityIdentifier("practice-knew")
        }
        .controlSize(.large).frame(maxWidth: .infinity)
    }

    private func grade(_ knew: Bool) {
        Task {
            await session.grade(knew: knew)
            await session.advance()
        }
    }
}

/// What the phone's language model said about the sentence, or why it said nothing. Grading goes on beside it.
struct CommentBlock: View {
    let state: PracticeSession.CommentState

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            switch state {
            case .checking: ProgressView()
            case .ready(let comment):
                Image(systemName: comment.isRight ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .foregroundStyle(comment.isRight ? .green : .orange).accessibilityHidden(true)
            case .unavailable, .failed:
                Image(systemName: "info.circle").foregroundStyle(.secondary).accessibilityHidden(true)
            }
            Text(text).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Comment: \(text)")
        .accessibilityIdentifier("practice-comment")
        .onChange(of: state) { _, now in
            if now != .checking { AccessibilityNotification.Announcement(text).post() }
        }
    }

    private var text: String {
        switch state {
        case .checking: "Checking..."
        case .ready(let comment):
            comment.isRight ? "Looks right" + (comment.problem.map { ". \($0)" } ?? "") : "Not quite. \(comment.problem ?? "")"
        case .unavailable(let reason): "No comment: \(Self.reason(reason)). Grade it yourself."
        case .failed: "No comment this time. Grade it yourself."
        }
    }

    private static func reason(_ reason: CommentAvailability.Reason) -> String {
        switch reason {
        case .deviceNotEligible: "this iPhone can't run the on-device language model"
        case .notEnabled: "Apple Intelligence is off in Settings"
        case .notReady: "the language model isn't ready yet"
        case .languageUnsupported: "the model doesn't support this language"
        }
    }
}

#if DEBUG
/// `comment-ms` (with `-uitest-probes`): milliseconds from submitting the sentence to its comment, as a one-point element.
struct CommentTimeProbe: View {
    let latency: Duration?

    var body: some View {
        if ProcessInfo.processInfo.arguments.contains(StallMeter.launchArgument), let latency {
            Text("·").font(.system(size: 1))
                .accessibilityIdentifier("comment-ms")
                .accessibilityValue(String(Int(latency / .milliseconds(1))))
        }
    }
}
#endif
