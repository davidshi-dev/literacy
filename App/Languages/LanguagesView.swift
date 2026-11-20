import LiteracyKit
import SwiftUI

/// Pickers for "I'm learning" and "My language". The phone's language is never used, so the phone can be set to the
/// learning language.
struct LanguagesView: View {
    let languages: LanguageSettings
    let onNativeChange: () -> Void
    @State private var packInstalled = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if languages.fellBack {
                    Section {
                        Label("Your language is no longer available for translation, so it was set back to English.",
                              systemImage: "exclamationmark.triangle")
                    }
                }
                Section {
                    LabeledContent("I'm learning", value: languages.learningName)
                } footer: {
                    Text("More languages are coming.")
                }
                Section {
                    NavigationLink {
                        NativeLanguagePicker(languages: languages, onChange: onNativeChange)
                    } label: {
                        LabeledContent("My language", value: languages.nativeName)
                    }
                    LanguagePackRow(languages: languages, installed: $packInstalled)
                } footer: {
                    Text(["Screens are translated into your language on your iPhone.",
                          "Each language has its own To Learn list. Switching keeps your current list.",
                          languages.definitionsNote.map { "\($0)." }]
                        .compactMap(\.self).joined(separator: " "))
                }
            }
            .navigationTitle("Languages")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .onDisappear { languages.fellBack = false }
        }
    }
}

private struct NativeLanguagePicker: View {
    let languages: LanguageSettings
    let onChange: () -> Void
    @State private var options: [Locale.Language]?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            if options?.isEmpty == true {
                ContentUnavailableView("No languages available",
                                       systemImage: "globe",
                                       description: Text("Translation from \(languages.learningName) isn't available on this device."))
            } else if let options {
                ForEach(options, id: \.minimalIdentifier) { option in
                    Button {
                        if option != languages.native {
                            languages.setNative(option)
                            onChange()
                        }
                        dismiss()
                    } label: {
                        HStack {
                            Text(LanguageNames.english(option)).foregroundStyle(.primary)
                            Spacer()
                            if option == languages.native {
                                Image(systemName: "checkmark").foregroundStyle(.tint)
                            }
                        }
                    }
                }
            } else {
                ProgressView()
            }
        }
        .navigationTitle("My language")
        .task {
            options = await NativeLanguageOptions.load(learning: languages.language.locale,
                                                       catalog: AppServices.catalog)
        }
    }
}
