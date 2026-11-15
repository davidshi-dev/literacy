import LiteracyKit
import SwiftUI

/// Says in plain words what telemetry and a filed report send (007-telemetry-logging Story 5). The text is
/// `TelemetryDisclosure`, which a unit test keeps in step with the fields the app sends.
struct WhatIsSentView: View {
    @Environment(\.dismiss) private var dismiss
    /// The declared events (`EventDeclaration`); each is listed with its fields.
    var declarations: [EventDeclaration] = []

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(TelemetryDisclosure.alwaysOn)
                }
                Section("Telemetry sends") {
                    ForEach(TelemetryDisclosure.items, id: \.text) { item in
                        Text(item.text)
                    }
                }
                if !declarations.isEmpty {
                    Section("Events and their values") {
                        ForEach(TelemetryDisclosure.events(declarations), id: \.self) { Text($0) }
                    }
                }
                Section("Never sent by telemetry") {
                    Text("Screenshots, the text read from them, translations, your words or anything you type.")
                }
                Section("Reports") {
                    Text(TelemetryDisclosure.reports)
                }
            }
            .navigationTitle("What is sent")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
