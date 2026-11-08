#if DEBUG || WORD_WIDGET_EXTENSION
import LiteracyKit
import SwiftUI
import WidgetKit

/// The word widgets' drawing (017-daily-word): the lock-screen layout and the home layout. Compiled into the
/// extension and, in debug builds, into the app, where the UI tests' gallery draws it. `word` is nil before any word
/// has been planned. The next button is the extension's own, passed in, so the view needs no intent.
struct WordWidgetView<NextButton: View>: View {
    let word: ScheduledWord?
    let link: URL?
    let family: WidgetFamily
    @ViewBuilder var nextButton: () -> NextButton
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if let word {
                if family == .systemMedium { home(word) } else { lock(word) }
            } else {
                Text("Open Literacy to choose your words.").font(.footnote)
            }
        }
        .widgetURL(link)
    }

    /// The word and its reading, then the meaning; at accessibility sizes the same on two lines.
    private func lock(_ word: ScheduledWord) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if typeSize.isAccessibilitySize {
                Text(word.reading.isEmpty ? word.word : "\(word.word) \(word.reading)").font(.headline).lineLimit(1)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(word.word).font(.headline)
                    Text(word.reading).font(.caption)
                }
                .lineLimit(1)
            }
            Text(word.meaning).font(.caption).lineLimit(typeSize.isAccessibilitySize ? 1 : 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label(word))
    }

    private func home(_ word: ScheduledWord) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(word.word).font(.title.bold()).lineLimit(1).minimumScaleFactor(0.5)
                if !word.reading.isEmpty { Text(word.reading).font(.subheadline) }
                Text(word.meaning).font(.subheadline).lineLimit(2)
                if let sentence = word.sentence {
                    Text(sentence).font(.footnote).lineLimit(2)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label(word) + (word.sentence.map { ". \($0)" } ?? ""))
            Spacer(minLength: 0)
            nextButton()
        }
    }

    private func label(_ word: ScheduledWord) -> String {
        [word.word, word.reading, word.meaning].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}
#endif

#if DEBUG || WORD_WIDGET_EXTENSION
/// The next control's picture: 44 pt square, hit area included, inside the button's label.
struct NextWordLabel: View {
    var body: some View {
        Image(systemName: "forward.fill").frame(width: 44, height: 44).contentShape(Rectangle())
    }
}
#endif
