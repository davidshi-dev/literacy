import AppIntents
import LiteracyKit
import SwiftUI
import WidgetKit

/// What the word widgets and the next control share: the service for the current language pair.
enum WordWidgetServices {
    /// nil when the dictionary or the To Learn list does not exist yet (the app has not run). The list is opened
    /// only if the app made it, never created here.
    static func service() async -> WordOfTheHourService? {
        let opened = await MainActor.run { () -> (VocabularyStore, any LearningLanguage, String)? in
            guard let store = try? VocabularyStore.sharedIfExists(appGroupID: AppGroup.id),
                  let languages = try? LanguageSettings() else { return nil }
            return (store, languages.language, languages.native.minimalIdentifier)
        }
        guard let (store, language, native) = opened else { return nil }
        return WordOfTheHourService(file: .shared, store: store, language: language, native: native)
    }

    /// The word on the schedule now, read without planning or opening the dictionary.
    static func scheduled(at now: Date) -> ScheduledWord? {
        let pair = LanguageSettingsStore(defaults: AppGroup.defaults).pair
        let key = WordSchedule.key(language: pair.learning, native: pair.native.minimalIdentifier)
        return WordScheduleFile.shared.read().pairs[key]?.current(at: now)
    }

    /// A failure the widget or its next control met, to the group's telemetry (the app sends it), like the app's own.
    static func report(_ stage: String, _ error: Error) {
        let pair = LanguageSettingsStore(defaults: AppGroup.defaults).pair
        TelemetryWriter.group.record(TelemetryErrorEntry(
            stage: stage, error: error, languagePairID: "\(pair.learning)>\(pair.native.minimalIdentifier)",
            appVersion: AppVersion.current))
    }

    static func link(_ word: ScheduledWord) -> URL {
        let pair = LanguageSettingsStore(defaults: AppGroup.defaults).pair
        return WordLink(language: pair.learning, native: pair.native.minimalIdentifier, text: word.word).url
    }
}

struct WordEntry: TimelineEntry {
    let date: Date
    let word: ScheduledWord?
}

struct WordProvider: TimelineProvider {
    func placeholder(in context: Context) -> WordEntry {
        WordEntry(date: .now, word: WordWidgetServices.scheduled(at: .now))
    }

    func getSnapshot(in context: Context, completion: @escaping (WordEntry) -> Void) {
        completion(WordEntry(date: .now, word: WordWidgetServices.scheduled(at: .now)))
    }

    /// Collects what is due, then the current word and every hour planned (`.after` the last one, which plans more).
    func getTimeline(in context: Context, completion: @escaping (Timeline<WordEntry>) -> Void) {
        nonisolated(unsafe) let completion = completion
        Task {
            var entries: [WordEntry] = []
            if let service = await WordWidgetServices.service() {
                do { try await service.collectDue() } catch { WordWidgetServices.report("word-of-the-hour", error) }
                do {
                    entries = try await service.timeline().map { WordEntry(date: $0.date, word: $0.word) }
                } catch { WordWidgetServices.report("word-of-the-hour", error) }
            }
            let end = entries.last?.date ?? .now.addingTimeInterval(3600)
            completion(Timeline(entries: entries.isEmpty ? [WordEntry(date: .now, word: nil)] : entries, policy: .after(end)))
        }
    }
}

struct WordWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WordOfTheHour", provider: WordProvider()) { entry in
            WordWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Word of the hour")
        .description("A new word to learn each waking hour.")
        .supportedFamilies([.accessoryRectangular, .systemMedium])
    }
}

private struct WordWidgetEntryView: View {
    let entry: WordEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        WordWidgetView(word: entry.word, link: entry.word.map(WordWidgetServices.link), family: family) {
            Button(intent: NextWordIntent()) { Image(systemName: "forward.fill") }
                .accessibilityLabel("Next word")
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }
}
