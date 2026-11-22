import Charts
import LiteracyKit
import SwiftUI

/// The progress screen (020): words per familiarity level by week, this week's numbers, the words that moved a level and
/// reading coverage beside earlier weeks. It shows the report it is given at once and reads a fresh one off the main actor.
struct ProgressReportView: View {
    let services: AppServices
    @State var report: ProgressReport?

    var body: some View {
        ScrollView {
            if let report {
                VStack(alignment: .leading, spacing: 24) {
                    chart(report)
                    thisWeek(report)
                    moved(report)
                    coverage(report)
                }
                .padding()
            } else {
                ProgressView().padding(.top, 80)
            }
        }
        .navigationTitle("Progress")
        .navigationBarTitleDisplayMode(.inline)
        .task { report = await services.progressReport() ?? report }
    }

    private func chart(_ report: ProgressReport) -> some View {
        let now = report.thisWeek
        return VStack(alignment: .leading, spacing: 8) {
            Text("Words per level").font(.headline)
            Chart {
                ForEach(report.weeks) { week in
                    ForEach(Familiarity.allCases, id: \.self) { level in
                        BarMark(x: .value("Week", week.weekStart, unit: .weekOfYear),
                                y: .value("Words", week.levelCounts[level.rawValue - 1]))
                            .foregroundStyle(by: .value("Level", level.title))
                    }
                }
            }
            .chartForegroundStyleScale(domain: Familiarity.allCases.map(\.title), range: Familiarity.allCases.map(\.color))
            .frame(height: 220)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Words per familiarity level, one bar per week")
            .accessibilityValue("This week: " + Familiarity.allCases.map { "\(now.levelCounts[$0.rawValue - 1]) \($0.title)" }
                .joined(separator: ", "))
            .accessibilityIdentifier("progress-chart")
        }
    }

    private func thisWeek(_ report: ProgressReport) -> some View {
        let week = report.thisWeek
        return VStack(alignment: .leading, spacing: 8) {
            Text("This week").font(.headline)
            row("Words met", "\(week.wordsMet)")
            row("New words", "\(week.newWords)")
            row("Words practised", "\(week.wordsPractised)")
            row("Cards answered", "\(week.answers)")
            row("Right", week.percentRight.map { "\($0)%" } ?? "none yet")
        }
        .accessibilityIdentifier("progress-this-week")
    }

    private func moved(_ report: ProgressReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Moved a level this week").font(.headline)
            if report.moved.isEmpty {
                Text("No word has moved a level this week.").foregroundStyle(.secondary)
            }
            ForEach(report.moved, id: \.text) { move in
                HStack {
                    Text(move.text)
                    Spacer()
                    Image(systemName: move.isUp ? "arrow.up" : "arrow.down").accessibilityHidden(true)
                    Text("\(move.from.title) to \(move.to.title)").foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(move.text), moved \(move.isUp ? "up" : "down") from \(move.from.title) to \(move.to.title)")
            }
        }
        .accessibilityIdentifier("progress-moved")
    }

    /// The share of words met in a week's captures that are at "Know" or higher, this week and the weeks before it.
    private func coverage(_ report: ProgressReport) -> some View {
        let earlier = report.weeks.dropLast().reversed().prefix(4)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Reading coverage").font(.headline)
            Text("Words in your captures that you know or better.").font(.caption).foregroundStyle(.secondary)
            row("This week", Self.percent(report.thisWeek.coverage))
            ForEach(Array(earlier)) { week in
                row("Week of \(week.weekStart.formatted(.dateTime.day().month(.abbreviated)))", Self.percent(week.coverage))
            }
        }
        .accessibilityIdentifier("progress-coverage")
    }

    private static func percent(_ share: Double?) -> String { share.map { "\(Int(($0 * 100).rounded()))%" } ?? "no captures" }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
            Spacer()
            Text(value).bold()
        }
        .accessibilityElement(children: .combine)
    }
}
