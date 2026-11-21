import Foundation

/// The one line at the top of Practice (020 Story 1).
public enum ProgressSummary {
    public static let noPractice = "No practice this week"

    /// "3 new words, 1 moved up, 67% right", or `noPractice` when no card was answered this week.
    public static func text(for report: ProgressReport) -> String {
        let week = report.thisWeek
        guard let right = week.percentRight else { return noPractice }
        let up = report.moved.filter(\.isUp).count
        return "\(week.newWords) new \(week.newWords == 1 ? "word" : "words"), \(up) moved up, \(right)% right"
    }
}
