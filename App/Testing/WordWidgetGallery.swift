#if DEBUG
import LiteracyKit
import SwiftUI
import WidgetKit

/// `-uitest-word-widget YES` (017-daily-word): the word widgets' views drawn in the app, since the simulator cannot
/// place a widget. The lock screen layouts are at their smallest supported size (160 x 72): a two-character word,
/// one character, four characters, a meaning too long for its room, and a word with no reading. The home medium
/// (329 wide) is at its natural height. The reference line is a caption at the current text size.
struct WordWidgetGallery: View {
    static let longMeaning = "test a very long meaning that cannot fit in the room beside the word however small its text"

    private func scheduled(_ word: String, _ reading: String, _ meaning: String, sentence: String? = nil) -> ScheduledWord {
        ScheduledWord(id: UUID(), date: .now, word: word, reading: reading, meaning: meaning, sentence: sentence, collected: true)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("tiān qì").font(.caption).accessibilityIdentifier("widget-ref-caption")
                widget(.accessoryRectangular, width: 160, id: "widget-lock", scheduled("天气", "tiān qì", "test weather"))
                widget(.accessoryRectangular, width: 160, id: "widget-lock-one", scheduled("水", "shuǐ", "test water"))
                widget(.accessoryRectangular, width: 160, id: "widget-lock-four", scheduled("天气预报", "tiān qì yù bào", "test forecast"))
                widget(.accessoryRectangular, width: 160, id: "widget-lock-long", scheduled("天气", "tiān qì", Self.longMeaning))
                widget(.accessoryRectangular, width: 160, id: "widget-lock-no-reading", scheduled("A", "", "test letter"))
                widget(.systemMedium, width: 329, id: "widget-home",
                       scheduled("天气", "tiān qì", "test weather, the state of the sky", sentence: "今天天气很好。"))
            }
            .padding()
        }
    }

    private func widget(_ family: WidgetFamily, width: CGFloat, id: String, _ word: ScheduledWord) -> some View {
        WordWidgetView(word: word, link: nil, family: family) {
            Button {} label: { NextWordLabel() }.accessibilityLabel("Next word")
        }
        .frame(width: width, height: family == .accessoryRectangular ? 72 : nil)
        .fixedSize(horizontal: false, vertical: family != .accessoryRectangular)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(id)
    }
}
#endif
