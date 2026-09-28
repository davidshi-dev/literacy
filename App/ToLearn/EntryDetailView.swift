import LiteracyKit
import SwiftUI
import UIKit

struct EntryDetailView: View {
    let entry: VocabEntry
    let services: AppServices
    let onChange: () -> Void
    @State private var confirmDelete = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                HStack {
                    Text(entry.text).font(.largeTitle)
                    Spacer()
                    FamiliarityBadge(level: entry.familiarity)
                }
                Picker("Familiarity", selection: Binding(get: { entry.familiarity }, set: { level in
                    try? services.store.setFamiliarity(level, for: entry); onChange()
                })) {
                    ForEach(Familiarity.allCases, id: \.self) { Text("\($0.rawValue)").tag($0) }
                }
                .pickerStyle(.segmented)
            }
            Section {
                if entry.readings.isEmpty {
                    Text("no definition").foregroundStyle(.secondary)
                }
                ForEach(entry.readings, id: \.self) { reading in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(reading.pronunciation).font(.headline)
                        Text(reading.definitions.joined(separator: "; ")).foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Meanings")
            } footer: {
                if let note = services.languages.definitionsNote { Text(note) }
            }
            Section("Seen \(entry.sightingCount)×") {
                ForEach(entry.occasions.sorted { $0.capturedAt > $1.capturedAt }) { occasion in
                    VStack(alignment: .leading, spacing: 6) {
                        if let crop = occasion.cropJPEG, let image = UIImage(data: crop) {
                            Image(uiImage: image).resizable().scaledToFit()
                                .frame(maxHeight: 120).clipShape(.rect(cornerRadius: 6))
                        }
                        Text(occasion.text)
                        if let reading = occasion.reading ?? derivedReading(occasion.text) {
                            Text(reading).font(.subheadline).foregroundStyle(.secondary)
                        }
                        if let translation = occasion.translation {
                            Text(translation).font(.subheadline)
                        }
                        HStack {
                            Label(occasion.origin == .keyboard ? "Keyboard" : "Screenshot",
                                  systemImage: occasion.origin == .keyboard ? "keyboard" : "camera.viewfinder")
                            Text(occasion.capturedAt, format: .dateTime.day().month().year().hour().minute())
                            if occasion.translation != nil {
                                // A list's sentences are all translated into its native language.
                                Text(LanguageNames.englishShort(Locale.Language(identifier: entry.native)))
                            }
                        }
                        .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Section {
                Button("Delete word", systemImage: "trash", role: .destructive) { confirmDelete = true }
            }
        }
        .navigationTitle(entry.text)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Delete \(entry.text) and everywhere it was seen?", isPresented: $confirmDelete,
                            titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                // Leave the screen first: reading a deleted model while this view is still
                // rendering traps in SwiftData.
                dismiss()
                Task {
                    try? await Task.sleep(for: .milliseconds(400))
                    try? services.store.delete(entry)
                    onChange()
                }
            }
        }
    }

    /// Sightings imported from 001 have no stored reading; derive it when the word is in the
    /// current learning language.
    private func derivedReading(_ text: String) -> String? {
        let language = services.languages.language
        guard language.id == entry.language else { return nil }
        return language.sentenceReading(of: text, words: language.segmenter.words(in: text))
    }
}
