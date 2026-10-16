import LiteracyKit
import SwiftUI

/// A multi-line field that stops taking text at `FeedbackReport.textLimit` Characters (the server's limit) and shows
/// how many are used once it comes near. `idPrefix` names the counter for the flows.
struct LimitedTextField: View {
    /// The counter shows from here, so the limit is no surprise.
    static let counterFrom = 1_800

    let title: String
    @Binding var text: String
    var lines: ClosedRange<Int> = 1...6
    var idPrefix = "report"
    /// Set when a paste or an edit was cut to the limit; cleared once the text is shorter than the limit again.
    @State private var wasCut = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField(title, text: $text, axis: .vertical)
                .lineLimit(lines)
                .onChange(of: text) { _, new in
                    if new.count > FeedbackReport.textLimit {
                        text = String(new.prefix(FeedbackReport.textLimit))
                        wasCut = true
                    } else if new.count < FeedbackReport.textLimit {
                        wasCut = false
                    }
                }
            if text.count >= Self.counterFrom {
                let used = text.count
                let over = used > FeedbackReport.textLimit
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(used) of \(FeedbackReport.textLimit)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(used >= FeedbackReport.textLimit ? Color.red : Color.secondary)
                        .accessibilityLabel(over
                            ? "\(used) of \(FeedbackReport.textLimit) characters. Over the limit; it will be shortened when sent."
                            : used == FeedbackReport.textLimit
                                ? "\(used) of \(FeedbackReport.textLimit) characters. That is the limit."
                                : "\(used) of \(FeedbackReport.textLimit) characters")
                        .accessibilityIdentifier("\(idPrefix)Counter")
                    if over {
                        Text("Over the limit. This report will be shortened to \(FeedbackReport.textLimit) characters when it is sent.")
                            .font(.caption).foregroundStyle(.red)
                            .accessibilityIdentifier("\(idPrefix)OverLimitNote")
                    } else if wasCut {
                        Text("Cut to \(FeedbackReport.textLimit) characters")
                            .font(.caption).foregroundStyle(.red)
                            .accessibilityIdentifier("\(idPrefix)CutNote")
                    }
                }
            }
        }
    }
}
