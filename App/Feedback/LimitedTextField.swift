import LiteracyKit
import SwiftUI

/// A multi-line field that stops at `FeedbackReport.textLimit` Characters (the server's limit). Near the limit it
/// shows how many are used. `idPrefix` names the counter for the flows.
struct LimitedTextField: View {
    /// The counter shows from this count.
    static let counterFrom = 1_800

    let title: String
    @Binding var text: String
    var lines: ClosedRange<Int> = 1...6
    var idPrefix = "report"
    /// True when a paste or edit was cut to the limit. False again when the text is shorter than the limit.
    @State private var wasCut = false
    /// Bumped on each cut. Otherwise a field whose stored text did not change keeps the typed text.
    @State private var cuts = 0
    @FocusState private var focused: Bool

    /// The binding the field writes through. It never stores more than the limit, so no frame shows more.
    private var limited: Binding<String> {
        Binding(get: { text }, set: { new in
            if new.count > FeedbackReport.textLimit {
                text = String(new.prefix(FeedbackReport.textLimit))
                wasCut = true
                cuts += 1
            } else {
                text = new
                if new.count < FeedbackReport.textLimit { wasCut = false }
            }
        })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField(title, text: limited, axis: .vertical)
                .lineLimit(lines)
                .focused($focused)
                .id(cuts)
                .onChange(of: cuts) { focused = true }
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
