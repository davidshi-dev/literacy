import LiteracyKit
import SwiftUI
import UIKit

/// Ladybug toolbar button: opens the report form. With a capture showing it also snapshots the
/// translated view and gathers the capture's original and passages, which the report always
/// carries (006-error-and-feature-reports FR-005, FR-014).
struct ReportButton: View {
    let screen: String
    var capture: CaptureSession?
    @State private var draft: ReportDraft?

    var body: some View {
        Button("Report", systemImage: "ladybug") {
            TelemetryWriter.app.flush()   // include the capture that just finished
            let telemetry = try? TelemetryStore.app.recent(10)
            draft = ReportDraft(screen: screen, telemetry: telemetry,
                                translatedView: capture == nil ? nil : Self.snapshot(), content: capture?.reportContent())
        }
        .sheet(item: $draft) { draft in
            ReportView(draft: draft)
        }
    }

    /// PNG of the key window, taken before the sheet covers it.
    @MainActor static func snapshot() -> Data? {
        guard let window = UIApplication.shared.connectedScenes
            .compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return nil }
        let renderer = UIGraphicsImageRenderer(bounds: window.bounds)
        return renderer.pngData { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: false) }
    }
}

struct ReportDraft: Identifiable {
    let id = UUID()
    let screen: String
    let telemetry: [TelemetrySnapshotEntry]?
    let translatedView: Data?
    /// Nil when no capture is showing: the report then has no images or text.
    let content: ReportCapture?
}

struct ReportView: View {
    let draft: ReportDraft
    @Environment(\.dismiss) private var dismiss
    @State private var kind: FeedbackReport.Kind = .bug
    @State private var description = ""
    @State private var expected = ""
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Picker("Kind", selection: $kind) {
                    Text("Bug").tag(FeedbackReport.Kind.bug)
                    Text("Feature").tag(FeedbackReport.Kind.feature)
                }
                .pickerStyle(.segmented)
                Section(kind == .bug ? "What happened?" : "What would you like?") {
                    TextField("Describe it", text: $description, axis: .vertical).lineLimit(3...8)
                }
                if kind == .bug {
                    Section("What did you expect?") {
                        TextField("Optional", text: $expected, axis: .vertical).lineLimit(2...6)
                    }
                }
                if let content = draft.content {
                    Section {
                        Label("Translated view", systemImage: "character.bubble")
                        Label("Original screenshot", systemImage: "photo")
                        Label("\(content.passages.count) passages with translations and word breakdowns",
                              systemImage: "text.alignleft")
                    } header: {
                        Text("Attached")
                    } footer: {
                        Text("These are always included and may show private content. They stay on this iPhone until the report is pulled to your Mac, then they're deleted.")
                    }
                }
                Section {
                    LabeledContent("Screen", value: draft.screen)
                    ForEach(draft.telemetry ?? [], id: \.self) { entry in
                        Text(entry.summary).font(.caption.monospaced()).foregroundStyle(.secondary)
                    }
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle("Report")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func save() {
        var report = FeedbackReport(kind: kind, description: description.trimmingCharacters(in: .whitespacesAndNewlines),
                                    expected: kind == .bug && !expected.isEmpty ? expected : nil,
                                    screen: draft.screen, appVersion: AppVersion.current, telemetry: draft.telemetry)
        report.passages = draft.content?.passages
        do {
            try FeedbackStore.app.add(report, attachment: draft.content?.original, translatedView: draft.translatedView)
            dismiss()
        } catch {
            self.error = "Couldn't save: \(error.localizedDescription)"
        }
    }
}
