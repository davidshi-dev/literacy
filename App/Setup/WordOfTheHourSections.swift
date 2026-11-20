import LiteracyKit
import SwiftUI

/// The word of the hour's choices (017-daily-word): the waking hours and the words per month, as form sections in
/// setup's list.
struct WordOfTheHourSections: View {
    let settings: WordOfTheHourSettings
    /// On a change of hours, drop the words planned for later.
    let hoursChanged: () -> Void
    @State private var first: Int
    @State private var last: Int
    @State private var perMonth: Int

    init(settings: WordOfTheHourSettings, hoursChanged: @escaping () -> Void) {
        self.settings = settings
        self.hoursChanged = hoursChanged
        _first = State(initialValue: settings.firstHour)
        _last = State(initialValue: settings.lastHour)
        _perMonth = State(initialValue: settings.wordsPerMonth)
    }

    var body: some View {
        Section {
            Picker("First word", selection: Binding(get: { first }, set: {
                settings.firstHour = $0
                first = settings.firstHour
                last = settings.lastHour
                hoursChanged()
            })) {
                ForEach(0...23, id: \.self) { Text(Self.label($0)).tag($0) }
            }
            .accessibilityLabel("First hour of the day for a new word")
            // The picker offers only hours from the first on, so the last hour never precedes the first.
            Picker("Last word", selection: Binding(get: { last }, set: {
                settings.lastHour = $0
                last = settings.lastHour
                hoursChanged()
            })) {
                ForEach(first...23, id: \.self) { Text(Self.label($0)).tag($0) }
            }
            .accessibilityLabel("Last hour of the day for a new word")
            SectionNote("The Word of the hour widget shows a new word each hour between these. Changes apply from the next word.")
        } header: {
            Text("Word of the hour")
        }
        Section {
            Picker("Words per month", selection: Binding(get: { perMonth }, set: {
                settings.wordsPerMonth = $0
                perMonth = settings.wordsPerMonth
            })) {
                ForEach(WordOfTheHourSettings.wordsPerMonthSteps, id: \.self) { Text("\($0)").tag($0) }
            }
            SectionNote("Each month brings a new set of words. A change applies from the next month.")
        }
    }

    private static func label(_ hour: Int) -> String {
        Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now)?
            .formatted(.dateTime.hour()) ?? "\(hour):00"
    }
}

/// A note under a section's rows. A section footer this long leaves setup's list blank part of the time at the
/// largest text sizes. A row lays out reliably.
struct SectionNote: View {
    let text: LocalizedStringKey
    init(_ text: LocalizedStringKey) { self.text = text }

    var body: some View {
        Text(text).font(.footnote).foregroundStyle(.secondary)
            .listRowBackground(Color.clear).listRowSeparator(.hidden)
    }
}
