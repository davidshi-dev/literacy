import SwiftUI

struct AboutView: View {
    /// The learning language's dictionary licence notice.
    let attribution: String
    /// The notices for the typing data (input engine and word list).
    let typingAttribution: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Dictionary") {
                    Text(attribution)
                    Link("Licence", destination: URL(string: "https://creativecommons.org/licenses/by-sa/4.0/")!)
                }
                Section("Typing") {
                    Text(typingAttribution)
                    Link("librime licence", destination: URL(string: "https://github.com/rime/librime/blob/master/LICENSE")!)
                    Link("jieba licence", destination: URL(string: "https://github.com/fxsjy/jieba/blob/master/LICENSE")!)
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
