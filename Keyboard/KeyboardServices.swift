import Foundation
import KeyboardCommon
import KeyboardKit
import LiteracyDictionary
import LiteracyKit

/// Loads what the `KeyboardController` needs without holding up the keys: the dictionary and translator off the main thread, then the shared list. Called each time
/// the keyboard appears, so a changed language pair applies the next time; what is already loaded is reused, one translator per language pair.
@MainActor
enum KeyboardServices {
    private static let loaded = LoadedServices()
    private static var store: VocabularyStore?
    private static var attaching: Task<Void, Never>?

    static func attach(to session: KeyboardController) {
        attaching?.cancel()
        let loaded = Self.loaded
        attaching = Task {
            // The pinyin engine first: typing is the default, and letters typed before it arrives are replayed.
            if let decoder = await Task.detached(priority: .userInitiated, operation: { loaded.decoder() }).value {
                session.attach(decoder: decoder)
            }
            let services = await Task.detached(priority: .userInitiated) {
                loaded.services()
            }.value
            guard !Task.isCancelled else { return }
            session.attach(language: services.language, translator: services.translator,
                           meaningTranslator: services.meaning)
            session.attach(collector: collector(services: services))
            // The newest captured words and sentences, so typing offers them first; one query, after the keys are up.
            if let store, let index = try? await CapturedPhraseIndex(store: store, language: services.language,
                                                               native: services.native.minimalIdentifier),
               !Task.isCancelled {
                // Checked after the await: the load runs detached, so a newer attach must not be overwritten by this one.
                session.attach(captured: index)
            }
        }
    }

    /// Only once the app has moved the list into the group: opening the
    /// shared store first would create an empty one there and the old list would never move in.
    /// The store is main-actor bound, so it is opened here, once, after the keys and suggestions are up.
    private static func collector(services: Services) -> (any KeyboardCollecting)? {
        if store == nil { store = (try? VocabularyStore.sharedIfExists(appGroupID: AppGroup.id)) ?? nil }
        return store.map {
            StoreKeyboardCollector(store: $0, language: services.language, native: services.native.minimalIdentifier)
        }
    }

    struct Services: Sendable {
        let language: any LearningLanguage
        let translator: AppleTranslator
        /// The learning language into the user's: what a candidate means.
        let meaning: AppleTranslator
        let native: Locale.Language
    }

    /// Languages and translators made so far, by pair. Used off the main thread, so under a lock.
    private final class LoadedServices: @unchecked Sendable {
        private let lock = NSLock()
        private var languages: [String: any LearningLanguage] = [:]
        private var translators: [String: AppleTranslator] = [:]
        private var meaningTranslators: [String: AppleTranslator] = [:]
        private var engine: RimeReadingDecoder?
        private var engineFailed = false
        /// `LearnedChoices.clearedStamp` as the engine last saw it.
        private var clearedStamp: String?

        /// The pinyin engine, opened once per process (librime keeps global state) over the tables in the
        /// app bundle, with the learned choices in the shared group. The first lookup pages the tables in, so one is made here, off the main thread.
        /// When the app has cleared the learned choices since the engine started, the engine forgets them too.
        func decoder() -> RimeReadingDecoder? {
            lock.withLock {
                let learned = LearnedChoices.shared
                if let engine {
                    if learned.clearedStamp != clearedStamp {
                        engine.clearLearnedChoices(emptyUserData: learned.erase)
                        clearedStamp = learned.clearedStamp
                    }
                    return engine
                }
                guard !engineFailed else { return nil }
                clearedStamp = learned.clearedStamp
                try? FileManager.default.createDirectory(at: learned.directory, withIntermediateDirectories: true)
                guard let opened = try? RimeReadingDecoder.bundled(userDataDir: learned.directory) else {
                    engineFailed = true
                    return nil
                }
                _ = opened.type("ni")
                opened.reset()
                engine = opened
                return opened
            }
        }

        func services() -> Services {
            let pair = LanguageSettingsStore(defaults: AppGroup.defaults).pair
            return lock.withLock {
                let language = languages[pair.learning] ?? load(pair.learning)
                languages[pair.learning] = language
                let key = "\(pair.native.minimalIdentifier)>\(pair.learning)"
                let translator = translators[key] ?? AppleTranslator(source: pair.native, target: language.locale,
                                                                     sampleText: "hello")
                if translators[key] == nil {
                    translators[key] = translator
                    // So the first translation after focusing a field doesn't pay the model load.
                    Task.detached(priority: .utility) { await translator.warmUp() }
                }
                let meaning = meaningTranslators[key] ?? AppleTranslator(source: language.locale, target: pair.native,
                                                                         sampleText: language.sampleText)
                if meaningTranslators[key] == nil {
                    meaningTranslators[key] = meaning
                    Task.detached(priority: .utility) { await meaning.warmUp() }
                }
                return Services(language: language, translator: translator, meaning: meaning, native: pair.native)
            }
        }

        private func load(_ id: String) -> any LearningLanguage {
            do {
                return try LearningLanguages.load(id, dictionary: BundledDictionary.url!)
            } catch {
                fatalError("Bundled dictionary missing: \(error)")
            }
        }
    }
}
