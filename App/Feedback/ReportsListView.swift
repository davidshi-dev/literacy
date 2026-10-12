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
                                Label(report.kind.title, systemImage: report.kind.symbol)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(report.kind.color)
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
            if let word = report.word {
                // A word report's fix is already applied to To Learn, so it is read-only (008-recognition-quality).
                Section("Word") {
                    Text(report.description)
                    if let note = word.note { Text(note).foregroundStyle(.secondary) }
                }
            } else {
                Picker("Kind", selection: $report.kind) {
                    Text("Bug").tag(FeedbackReport.Kind.bug)
                    Text("Feature").tag(FeedbackReport.Kind.feature)
                }
                .pickerStyle(.segmented)
                Section("Description") {
                    TextField("Describe it", text: $report.description, axis: .vertical)
                }
            }
            if report.kind == .bug {
                Section("Expected") {
                    TextField("Optional", text: Binding(get: { report.expected ?? "" },
                                                        set: { report.expected = $0.isEmpty ? nil : $0 }),
                              axis: .vertical)
                }
            }
            if let data = FeedbackStore.app.translatedView(for: report), let image = UIImage(data: data) {
                Section("Translated view") {
                    Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 320)
                }
            }
            if let data = FeedbackStore.app.attachment(for: report), let image = UIImage(data: data) {
                Section("Original screenshot") {
                    Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 320)
                }
            }
            if let passages = report.passages, !passages.isEmpty {
                Section("\(passages.count) passages") {
                    ForEach(passages, id: \.self) { passage in
                        VStack(alignment: .leading) {
                            Text(passage.text)
                            if let translation = passage.translation { Text(translation).foregroundStyle(.secondary) }
                        }
                    }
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
        .navigationTitle(report.kind.title)
        .onDisappear {
            try? FeedbackStore.app.update(report)
            onChange()
        }
    }
}

private extension FeedbackReport.Kind {
    var title: String {
        switch self {
        case .bug: "Bug"
        case .feature: "Feature"
        case .word: "Word"
        }
    }

    var symbol: String {
        switch self {
        case .bug: "ladybug"
        case .feature: "lightbulb"
        case .word: "exclamationmark.bubble"
        }
    }

    var color: Color {
        switch self {
        case .bug: .red
        case .feature: .orange
        case .word: .purple
        }
    }
}
