import LiteracyKit
import SwiftUI
import UIKit

/// Ladybug toolbar button: snapshots the screen as it is now, then opens the report form.
struct ReportButton: View {
    let screen: String
    var timings: String? = nil
    @State private var draft: ReportDraft?

    var body: some View {
        Button("Report", systemImage: "ladybug") {
            draft = ReportDraft(screen: screen, timings: timings, snapshot: Self.snapshot())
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
    let timings: String?
    let snapshot: Data?
}

struct ReportView: View {
    let draft: ReportDraft
    @Environment(\.dismiss) private var dismiss
    @State private var kind: FeedbackReport.Kind = .bug
    @State private var description = ""
    @State private var expected = ""
    @State private var attach = false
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
                    if let timings = draft.timings, !timings.isEmpty {
                        Text(timings).font(.caption.monospaced()).foregroundStyle(.secondary)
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
                                    screen: draft.screen, appVersion: Self.appVersion, timings: draft.timings)
        do {
            try FeedbackStore.app.add(report, attachment: attach ? draft.snapshot : nil)
            dismiss()
        } catch {
            self.error = "Couldn't save: \(error.localizedDescription)"
        }
    }

    static var appVersion: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
    }
}
