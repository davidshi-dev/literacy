import SwiftUI
import LiteracyKit

struct AboutView: View {
    /// The licence notices of the learning language's bundled data.
    let credits: [LicenceCredit]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(credits, id: \.title) { credit in
                    Section(credit.title) {
                        Text(credit.notice)
                        ForEach(credit.links, id: \.url) { link in
                            Link(link.title, destination: link.url).accessibilityLabel("\(credit.title): \(link.title)")
                        }
                    }
                }
                Section("Licences") {
                    NavigationLink("Full licence texts") { LicencesView() }
                        .accessibilityIdentifier("about-licences")
                }
                Section("Privacy") {
                    NavigationLink("What is sent") { WhatIsSentView(declarations: UsageEvents.all) }
                        .accessibilityIdentifier("about-what-is-sent")
                    Text("Screenshots are processed on your iPhone and never saved. Only the words you choose to save are kept, with the sentence and a small crop of where you saw them.")
                }
            }
            .navigationTitle("About")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
