import LiteracyKit
import SwiftUI
import UIKit

/// Ladybug toolbar button: opens the report form. With a capture showing it also snapshots the
/// translated view and gathers the capture's original and passages, which the report always
/// carries.
struct ReportButton: View {
    let screen: String
    var capture: CaptureSession?
    @State private var draft: ReportDraft?

    var body: some View {
        Button("Report", systemImage: "ladybug") {
            // The form opens at once: the view and original are kept as they are now and encoded when
            // the report is saved; telemetry is read off the main thread.
            draft = ReportDraft(screen: screen, translatedView: capture == nil ? nil : Self.snapshot(),
                                content: capture?.reportContent())
        }
        .sheet(item: $draft) { draft in
            ReportView(draft: draft)
        }
    }

    /// The key window's pixels, taken before the sheet covers it. Not encoded: `ReportImage` does that later.
    @MainActor static func snapshot() -> ReportImage? {
        #if SHARE_EXTENSION
        return nil   // the share extension has no reports and no access to the app's windows
        #else
        guard let window = UIApplication.shared.connectedScenes
            .compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return nil }
        let renderer = UIGraphicsImageRenderer(bounds: window.bounds)
        let image = renderer.image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: false) }
        #if DEBUG
        if let cg = image.cgImage { ImageHoldProbe.shared.noteSnapshot(cg) }
        #endif
        return image.cgImage.map(ReportImage.pixels)
        #endif
    }
}

struct ReportDraft: Identifiable {
    let id = UUID()
    let screen: String
    let translatedView: ReportImage?
    /// Nil when no capture is showing: the report then has no images or text.
    let content: ReportCapture?
    /// What the description starts as (the recovery screen's error text).
    var description = ""
}

struct ReportView: View {
    let draft: ReportDraft
    @Environment(\.dismiss) private var dismiss
    @State private var kind: FeedbackReport.Kind = .bug
    @State private var description: String
    @State private var expected = ""
    @State private var error: String?
    @State private var saving = false
    /// Read off the main thread once the form is open, so opening never waits for it.
    @State private var telemetry: [TelemetrySnapshotEntry]?

    init(draft: ReportDraft) {
        self.draft = draft
        _description = State(initialValue: draft.description)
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
                    LimitedTextField(title: "Describe it", text: $description, lines: 3...8, idPrefix: "description")
                }
                if kind == .bug {
                    Section("What did you expect?") {
                        LimitedTextField(title: "Optional", text: $expected, lines: 2...6, idPrefix: "expected")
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
                        Text("These are always included and may show private content. They stay on this iPhone until the report is sent, then they're deleted.")
                    }
                }
                Section {
                    LabeledContent("Screen", value: draft.screen)
                    ForEach(telemetry ?? [], id: \.self) { entry in
                        Text(entry.summary).font(.caption.monospaced()).foregroundStyle(.secondary)
                    }
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .task { telemetry = await TelemetryWriter.app.recent(FeedbackReport.telemetryLimit) }
            .navigationTitle("Report")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(saving || description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func save() async {
        saving = true
        defer { saving = false }
        let telemetry = if let telemetry { telemetry } else { await TelemetryWriter.app.recent(FeedbackReport.telemetryLimit) }
        var report = FeedbackReport(kind: kind, description: description.trimmingCharacters(in: .whitespacesAndNewlines),
                                    expected: kind == .bug && !expected.isEmpty ? expected : nil,
                                    screen: draft.screen, appVersion: AppVersion.current, telemetry: telemetry)
        report.passages = draft.content?.passages
        do {
            try await FeedbackStore.group.add(report, attachment: draft.content?.original, translatedView: draft.translatedView)
            AppServices.shared.reportChanged()
            dismiss()
        } catch {
            self.error = "Couldn't save: \(error.localizedDescription)"
        }
    }
}
