import Charts
import LiteracyKit
import SwiftUI

/// The progress screen (020): words per familiarity level by week, then this week's numbers with the app gate's. It shows the report it is given at once and reads a fresh one off the main actor.
struct ProgressReportView: View {
    let services: AppServices
    @State var report: ProgressReport?
    @State private var gate: (today: GateTally, week: GateTally)?

    var body: some View {
        ScrollView {
            if let report {
                VStack(alignment: .leading, spacing: 24) {
                    chart(report)
                    // The gate numbers sit beside the identified list, not inside it, so they keep their own identifier.
                    VStack(alignment: .leading, spacing: 16) {
                        thisWeek(report)
                        if let gate { gateNumbers(gate).frame(maxWidth: .infinity) }
                    }
                }
                .padding()
            } else {
                ProgressView().padding(.top, 80)
            }
        }
        .navigationTitle("Progress")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            gate = await services.gateTallies()
            report = await services.progressReport() ?? report
        }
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

    /// The gates passed and cards answered on the blocking screen, shown when an app is gated.
    private func gateNumbers(_ gate: (today: GateTally, week: GateTally)) -> some View {
        VStack(spacing: 8) {
            Text("App gate").font(.headline)
            Grid(horizontalSpacing: 24, verticalSpacing: 4) {
                GridRow {
                    Text("")
                    Text("Gates passed").font(.caption).foregroundStyle(.secondary)
                    Text("Cards answered").font(.caption).foregroundStyle(.secondary)
                }
                GridRow {
                    Text("Today").font(.caption).foregroundStyle(.secondary)
                    Text("\(gate.today.passes)").font(.title.bold())
                    Text("\(gate.today.answered)").font(.title.bold())
                }
                GridRow {
                    Text("This week").font(.caption).foregroundStyle(.secondary)
                    Text("\(gate.week.passes)").font(.title.bold())
                    Text("\(gate.week.answered)").font(.title.bold())
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("App gate. Today \(Self.spoken(gate.today)). This week \(Self.spoken(gate.week)).")
        .accessibilityIdentifier("progress-gate-counts")
    }

    private static func spoken(_ p: GateTally) -> String {
        "\(p.passes) \(p.passes == 1 ? "gate" : "gates") passed, \(p.answered) \(p.answered == 1 ? "card" : "cards") answered"
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
            Spacer()
            Text(value).bold()
        }
        .accessibilityElement(children: .combine)
    }
}
