/// The rule for a report text field: it never holds more than `FeedbackReport.textLimit` Characters, a counter shows
/// from `counterFrom`, and a note says when an edit or paste was cut.
public struct ReportTextLimit: Sendable, Equatable {
    public static let counterFrom = 1_800
    /// True after an edit was cut to the limit. False again once the text is shorter than the limit.
    public private(set) var wasCut = false

    public init() {}

    public static func showsCounter(_ count: Int) -> Bool { count >= counterFrom }

    /// The text to store for `new`, and whether it was cut.
    public mutating func apply(_ new: String) -> (text: String, cut: Bool) {
        if new.count > FeedbackReport.textLimit {
            wasCut = true
            return (String(new.prefix(FeedbackReport.textLimit)), true)
        }
        if new.count < FeedbackReport.textLimit { wasCut = false }
        return (new, false)
    }
}
