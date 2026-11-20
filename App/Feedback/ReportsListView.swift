import LiteracyKit
import SwiftUI
import UIKit

/// Reports filed on this iPhone, each waiting, sent or failed (006-error-and-feature-reports).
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
                                status(of: report)
                                Spacer()
                                Text(report.createdAt, format: .dateTime.day().month().hour().minute())
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Text(report.description).lineLimit(2)
                            if let reason = report.failed {
                                Text(reason).font(.caption).foregroundStyle(.red)
                            }
                        }
                    }
                    .swipeActions(edge: .leading) {
                        if report.failed != nil {
                            Button("Retry", systemImage: "arrow.clockwise") { retry(report) }
                        }
                    }
                }
                .onDelete { offsets in
                    for index in offsets {
                        let report = reports[index]
                        try? FeedbackStore.group.delete(report)
                        AppServices.shared.reportChanged(report.id)   // cancels its upload in flight
                    }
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

    @ViewBuilder private func status(of report: FeedbackReport) -> some View {
        if report.sent {
            Label("Sent", systemImage: "checkmark.circle").font(.caption).foregroundStyle(.green)
        } else if report.failed != nil {
            Button { retry(report) } label: {
                Label("Failed · Retry", systemImage: "exclamationmark.triangle").font(.caption)
            }
            .buttonStyle(.borderless).foregroundStyle(.red)
            .accessibilityLabel("Failed. Retry sending this report")
        } else {
            Label("Waiting", systemImage: "clock").font(.caption).foregroundStyle(.orange)
        }
    }

    private func retry(_ report: FeedbackReport) {
        try? FeedbackStore.group.retry(report.id)
        AppServices.shared.reportChanged()
        reload()
    }

    private func reload() {
        reports = (try? FeedbackStore.group.all()) ?? []
    }
}

private struct ReportDetailView: View {
    @State var report: FeedbackReport
    @State private var opened: FeedbackReport?
    let onChange: () -> Void

    var body: some View {
        Form {
            if let word = report.word {
                // A word report's fix is already in To Learn, so the report is read-only (008-recognition-quality).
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
                    LimitedTextField(title: "Describe it", text: $report.description, lines: 1...8, idPrefix: "description")
                }
            }
            if report.kind == .bug {
                Section("Expected") {
                    LimitedTextField(title: "Optional", text: Binding(get: { report.expected ?? "" },
                                                                      set: { report.expected = $0.isEmpty ? nil : $0 }),
                                     lines: 1...6, idPrefix: "expected")
                }
            }
            if let data = FeedbackStore.group.translatedView(for: report), let image = UIImage(data: data) {
                Section("Translated view") {
                    Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 320)
                }
            }
            if let data = FeedbackStore.group.attachment(for: report), let image = UIImage(data: data) {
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
        .onAppear { if opened == nil { opened = report } }
        .onDisappear {
            // A sent report is final. A waiting or failed report is saved and sent again.
            guard !report.sent, let opened,
                  (try? FeedbackStore.group.saveEdit(report, from: opened)) == true else { return }
            AppServices.shared.reportChanged(report.id)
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
