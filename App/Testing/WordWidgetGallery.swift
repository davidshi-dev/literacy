#if DEBUG
import LiteracyKit
import SwiftUI
import WidgetKit

/// `-uitest-word-widget YES` (017-daily-word): the word widgets' views drawn in the app, since the simulator cannot
/// place a widget. Each is at its smallest supported size (lock screen 160 x 72, home medium 329 x 155) and at its
/// natural height, so the UI test can measure what the text needs. The two reference lines give the height of a
/// headline and a caption at the current text size.
struct WordWidgetGallery: View {
    private let word = ScheduledWord(id: UUID(), date: .now, word: "天气", reading: "tiān qì", meaning: "test weather, the state of the sky",
                                     sentence: "今天天气很好。", collected: true)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("天气").font(.headline).accessibilityIdentifier("widget-ref-headline")
                Text("tiān qì").font(.caption).accessibilityIdentifier("widget-ref-caption")
                widget(.accessoryRectangular, width: 160, id: "widget-lock")
                widget(.systemMedium, width: 329, id: "widget-home")
            }
            .padding()
        }
    }

    private func widget(_ family: WidgetFamily, width: CGFloat, id: String) -> some View {
        WordWidgetView(word: word, link: nil, family: family) {
            Button {} label: { NextWordLabel() }.accessibilityLabel("Next word")
        }
        .frame(width: width)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier(id)
    }
}
#endif
