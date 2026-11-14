#if DEBUG || WORD_WIDGET_EXTENSION
import LiteracyKit
import SwiftUI
import UIKit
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

    /// The word in a square as tall as the widget, on the left, drawn as large as fits in it whatever the text size;
    /// the reading and the meaning in small text in the rest of the width, each its own accessibility element so
    /// VoiceOver reads word, reading, meaning in turn. The small text follows the text size as far as the reading
    /// fits in full on one line with a line of the meaning under it, and stays at the largest size that does; a
    /// meaning too long for the room ends in an ellipsis (Text truncates to its frame).
    private func lock(_ word: ScheduledWord) -> some View {
        GeometryReader { box in
            HStack(spacing: 6) {
                WordSquare(text: word.word, side: box.size.height)
                // The first size, largest to smallest, whose probe fits the room is drawn; the probe is the reading on
                // one line over one line of the meaning (zero width: only its height counts), and the text is laid
                // over it at that size in the whole room.
                ViewThatFits {
                    ForEach(DynamicTypeSize.allCases.filter { $0 <= typeSize }.reversed(), id: \.self) { size in
                        smallText(word, probe: true)
                            .overlay(alignment: .topLeading) { smallText(word, probe: false) }
                            .dynamicTypeSize(size)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .clipped()
            }
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private func smallText(_ word: ScheduledWord, probe: Bool) -> some View {
        if probe {
            VStack(alignment: .leading, spacing: 2) {
                if !word.reading.isEmpty { Text(word.reading).font(.caption).lineLimit(1).fixedSize() }
                Text(word.meaning).font(.caption2).lineLimit(1).frame(width: 0, alignment: .leading)
            }
            .hidden()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                if !word.reading.isEmpty { Text(word.reading).font(.caption).lineLimit(1) }
                Text(word.meaning).font(.caption2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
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
/// A word in a `side` x `side` square, as large as fits: n characters make a grid of ceil(sqrt(n)) per side, so one
/// character fills the square, two to four sit on two lines at half its height, five to nine on three lines at a third.
/// Each line is `side / lines` tall including its leading, so the lines fit the square.
struct WordSquare: View {
    let text: String
    let side: CGFloat

    var body: some View {
        let perLine = Int(Double(text.count).squareRoot().rounded(.up))
        let lineHeight = side / CGFloat(max(perLine, 1))
        let size = lineHeight / (UIFont.systemFont(ofSize: 100).lineHeight / 100)
        let characters = Array(text)
        let lines = stride(from: 0, to: characters.count, by: max(perLine, 1)).map {
            String(characters[$0 ..< min($0 + perLine, characters.count)])
        }
        VStack(spacing: 0) {
            ForEach(lines.indices, id: \.self) { Text(lines[$0]).font(.system(size: size)).lineLimit(1).frame(height: lineHeight) }
        }
        .frame(width: side, height: side)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityIdentifier("widget-lock-word")
        .accessibilitySortPriority(1)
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
