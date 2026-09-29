import LiteracyKit
import SwiftUI
import UIKit

/// Ladybug toolbar button: snapshots the screen as it is now, then opens the report form.
struct ReportButton: View {
    let screen: String
    /// A capture is showing: its screen attaches by default (006-error-and-feature-reports FR-005, constitution 4.1.0).
    var capture = false
    @State private var draft: ReportDraft?

    var body: some View {
        Button("Report", systemImage: "ladybug") {
            TelemetryWriter.app.flush()   // include the capture that just finished
            let telemetry = try? TelemetryStore.app.recent(10)
            draft = ReportDraft(screen: screen, telemetry: telemetry, snapshot: Self.snapshot(), capture: capture)
        }
        .sheet(item: $draft) { draft in
            ReportView(draft: draft)
        }
    }

    /// PNG of the key window, taken before the sheet covers it. Kept only if the user attaches it.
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
    let snapshot: Data?
    let capture: Bool
}

struct ReportView: View {
    let draft: ReportDraft
    @Environment(\.dismiss) private var dismiss
    @State private var kind: FeedbackReport.Kind = .bug
    @State private var description = ""
    @State private var expected = ""
    @State private var attach: Bool
    @State private var error: String?

    init(draft: ReportDraft) {
        self.draft = draft
        _attach = State(initialValue: draft.capture)
    }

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
                if let snapshot = draft.snapshot, let image = UIImage(data: snapshot) {
                    Section {
                        Toggle("Attach this screen", isOn: $attach)
                        if attach {
                            Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 220)
                        }
                    } footer: {
                        Text("The image may show private content. It stays on this iPhone until the report is pulled to your Mac, then it's deleted.")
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
        let report = FeedbackReport(kind: kind, description: description.trimmingCharacters(in: .whitespacesAndNewlines),
                                    expected: kind == .bug && !expected.isEmpty ? expected : nil,
                                    screen: draft.screen, appVersion: AppVersion.current, telemetry: draft.telemetry)
        do {
            try FeedbackStore.app.add(report, attachment: attach ? draft.snapshot : nil)
            dismiss()
        } catch {
            self.error = "Couldn't save: \(error.localizedDescription)"
        }
    }
}
