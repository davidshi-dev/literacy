import SwiftUI

struct AboutView: View {
    /// The learning language's dictionary licence notice.
    let attribution: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Dictionary") {
                    Text(attribution)
                    Link("Licence", destination: URL(string: "https://creativecommons.org/licenses/by-sa/4.0/")!)
                }
                Section("Example sentences") {
                    Text("Example sentences come from Tatoeba (https://tatoeba.org), CC BY 2.0 FR, shared by its contributors.")
                    Link("Tatoeba", destination: URL(string: "https://tatoeba.org")!)
                }
                Section("Privacy") {
                    Text("Screenshots are processed on your iPhone and never saved. Only the words you choose to save are kept, with the sentence and a small crop of where you saw them.")
                }
            }
            .navigationTitle("About")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
