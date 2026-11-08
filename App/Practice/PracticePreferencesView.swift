import LiteracyKit
import SwiftUI

/// The practice choices, as form sections: in setup's list and in practice's settings (011-word-practice Story 6).
struct PracticePreferencesSections: View {
    let preferences: PracticePreferences
    /// Whether the learning language has a reading aid; without one, the kinds that type it are not offered.
    let hasReadingAid: Bool
    @State private var kinds: Set<CardKind>
    @State private var length: Int
    @State private var newPerDay: Int

    init(preferences: PracticePreferences, hasReadingAid: Bool) {
        self.preferences = preferences
        self.hasReadingAid = hasReadingAid
        _kinds = State(initialValue: preferences.kinds)
        _length = State(initialValue: preferences.sessionLength)
        _newPerDay = State(initialValue: preferences.newPerDay)
    }

    var body: some View {
        Section {
            ForEach(CardKind.allCases.filter { hasReadingAid || ![.writeReading, .writeSentenceReading].contains($0) }, id: \.self) { kind in
                Toggle(kind.title, isOn: Binding(get: { kinds.contains(kind) }, set: { on in
                    if on { kinds.insert(kind) } else { kinds.remove(kind) }
                    preferences.kinds = kinds
                    kinds = preferences.kinds
                }))
                .disabled(kinds == [kind])
            }
        } header: {
            Text("Cards")
        } footer: {
            if kinds.count == 1 { Text("At least one kind of card stays on.") }
        }
        Section {
            Picker("Cards per session", selection: Binding(get: { length }, set: {
                length = $0
                preferences.sessionLength = $0
            })) {
                ForEach(PracticePreferences.sessionLengths, id: \.self) { Text("\($0)").tag($0) }
            }
            Picker("New words per day", selection: Binding(get: { newPerDay }, set: {
                newPerDay = $0
                preferences.newPerDay = $0
            })) {
                ForEach(PracticePreferences.newPerDayChoices, id: \.self) { Text("\($0)").tag($0) }
            }
        } footer: {
            Text("Changes apply from the next session.")
        }
    }
}

extension CardKind {
    var title: String {
        switch self {
        case .read: "Read the word where you met it"
        case .writeReading: "Write the word's reading"
        case .chooseMeaning: "Choose the word's meaning"
        case .writeSentence: "Write a sentence with the word"
        case .writeSentenceReading: "Write a sentence in the reading aid"
        case .translate: "Translate a sentence"
        case .fillGap: "Fill the gap in a sentence"
        }
    }
}
