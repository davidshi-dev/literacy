import LiteracyKit
import SwiftUI

/// The full licence texts of the bundled data and libraries (`LicenceTexts`), read off the main actor and built lazily.
struct LicencesView: View {
    @State private var paragraphs: [String] = []

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(Array(paragraphs.enumerated()), id: \.offset) { offset, paragraph in
                    Text(paragraph).font(.footnote)
                        .accessibilityIdentifier(offset == paragraphs.count - 1 ? "licences-end" : offset == 0 ? "licences-start" : "licences-paragraph")
                }
            }
            .padding()
        }
        .navigationTitle("Licences")
        .navigationBarTitleDisplayMode(.inline)
        .task { paragraphs = await Task.detached { LicenceTexts.paragraphs() }.value }
    }
}
