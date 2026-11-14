#if DEBUG
import LiteracyKit
import SwiftUI
import WidgetKit

/// `-uitest-word-widget YES` (017-daily-word): the word widgets' views drawn in the app, since the simulator cannot
/// place a widget. The lock screen layouts are at their smallest supported size (160 x 72, one with a word that
/// has no reading); the home medium (329 wide) is at its natural height.
struct WordWidgetGallery: View {
    private let word = ScheduledWord(id: UUID(), date: .now, word: "天气", reading: "tiān qì", meaning: "test weather, the state of the sky",
                                     sentence: "今天天气很好。", collected: true)

    private var noReading: ScheduledWord {
        ScheduledWord(id: UUID(), date: .now, word: "A", reading: "", meaning: "test letter", sentence: nil, collected: true)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                widget(.accessoryRectangular, width: 160, id: "widget-lock")
                widget(.accessoryRectangular, width: 160, id: "widget-lock-no-reading", word: noReading)
                widget(.systemMedium, width: 329, id: "widget-home")
            }
            .padding()
        }
    }

    private func widget(_ family: WidgetFamily, width: CGFloat, id: String, word: ScheduledWord? = nil) -> some View {
        WordWidgetView(word: word ?? self.word, link: nil, family: family) {
            Button {} label: { NextWordLabel() }.accessibilityLabel("Next word")
        }
        .frame(width: width, height: family == .accessoryRectangular ? 72 : nil)
        .fixedSize(horizontal: false, vertical: family != .accessoryRectangular)
        .accessibilityIdentifier(id)
    }
}
#endif
