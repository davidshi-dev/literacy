import LiteracyKit
import SwiftUI
import UIKit

/// Reports filed on this iPhone. `tools/pull_feedback.sh` copies them into the repo backlog.
struct ReportsListView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var reports: [FeedbackReport] = []

    var body: some View {
        NavigationStack {
            List {
                ForEach(reports) { report in
                    NavigationLink {
                        ReportDetailView(report: report, onChange: reload)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Label(report.kind == .bug ? "Bug" : "Feature",
                                      systemImage: report.kind == .bug ? "ladybug" : "lightbulb")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(report.kind == .bug ? .red : .orange)
                                if report.pulled {
                                    Text("Pulled").font(.caption).foregroundStyle(.green)
                                }
                                Spacer()
                                Text(report.createdAt, format: .dateTime.day().month().hour().minute())
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Text(report.description).lineLimit(2)
                        }
                    }
                }
                .onDelete { offsets in
                    for index in offsets { try? FeedbackStore.app.delete(reports[index]) }
                    reload()
                }
            }
            .overlay {
                if reports.isEmpty {
                    ContentUnavailableView("No reports", systemImage: "ladybug",
                                           description: Text("Tap the ladybug on any screen to report a bug or idea."))
                }
            }
            .navigationTitle("Reports (\(reports.count))")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .onAppear(perform: reload)
    }

    private func reload() {
        reports = (try? FeedbackStore.app.all()) ?? []
    }
}

private struct ReportDetailView: View {
    @State var report: FeedbackReport
    let onChange: () -> Void

    var body: some View {
        Form {
            Picker("Kind", selection: $report.kind) {
                Text("Bug").tag(FeedbackReport.Kind.bug)
                Text("Feature").tag(FeedbackReport.Kind.feature)
            }
            .pickerStyle(.segmented)
            Section("Description") {
                TextField("Describe it", text: $report.description, axis: .vertical)
            }
            if report.kind == .bug {
                Section("Expected") {
                    TextField("Optional", text: Binding(get: { report.expected ?? "" },
                                                        set: { report.expected = $0.isEmpty ? nil : $0 }),
                              axis: .vertical)
                }
            }
            if let data = FeedbackStore.app.attachment(for: report), let image = UIImage(data: data) {
                Section("Attached screen") {
                    Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 320)
                }
            }
            Section("Context") {
                LabeledContent("Screen", value: report.screen)
                LabeledContent("Version", value: report.appVersion)
                LabeledContent("Filed", value: report.createdAt.formatted())
                ForEach(report.telemetry ?? [], id: \.self) { entry in
                    Text(entry.summary).font(.caption.monospaced())
                }
            }
        }
        .navigationTitle(report.kind == .bug ? "Bug" : "Feature")
        .onDisappear {
            try? FeedbackStore.app.update(report)
            onChange()
        }
    }
}
