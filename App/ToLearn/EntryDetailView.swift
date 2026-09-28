import LiteracyKit
import SwiftUI
import UIKit

struct EntryDetailView: View {
    let entry: VocabEntry
    let services: AppServices
    let onChange: () -> Void

    var body: some View {
        List {
            Section {
                HStack {
                    Text(entry.simplified).font(.largeTitle)
                    Spacer()
                    TierBadge(tier: entry.tier)
                }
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
            Section("Seen in (\(entry.sources.count))") {
                ForEach(entry.sources.sorted { $0.capturedAt > $1.capturedAt }) { source in
                    VStack(alignment: .leading, spacing: 6) {
                        if let image = UIImage(data: source.cropJPEG) {
                            Image(uiImage: image).resizable().scaledToFit()
                                .frame(maxHeight: 120).clipShape(.rect(cornerRadius: 6))
                        }
                        Text(source.sentence)
                        Text(source.capturedAt, format: .dateTime.day().month().year().hour().minute())
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Section {
                if entry.tier != .rarely {
                    Button("Push back to \(PriorityTier(rawValue: entry.tier.rawValue + 1)!.title)", systemImage: "arrow.down.to.line") {
                        try? services.store.pushBack(entry); onChange()
                    }
                }
                if entry.tier != .now {
                    Button("Bring forward to Now", systemImage: "arrow.up.to.line") {
                        try? services.store.bringForward(entry); onChange()
                    }
                }
            }
        }
        .navigationTitle(entry.simplified)
        .navigationBarTitleDisplayMode(.inline)
    }
}
