import Foundation
import LiteracyDictionary
import LiteracyKit

/// Loads what the `KeyboardSession` needs without holding up the keys (004-keyboard-translate-and-capture
/// FR-036): the dictionary and translator off the main thread, then the shared list. Called each time
/// the keyboard appears, so a changed language pair or Full Access setting applies the next time
/// (FR-005); what is already loaded is reused, one translator per language pair.
@MainActor
enum KeyboardServices {
    private static let loaded = LoadedServices()
    private static var store: VocabularyStore?
    private static var attaching: Task<Void, Never>?

    static func attach(to session: KeyboardSession, hasFullAccess: Bool) {
        attaching?.cancel()
        let loaded = Self.loaded
        attaching = Task {
            let services = await Task.detached(priority: .userInitiated) {
                loaded.services(hasFullAccess: hasFullAccess)
            }.value
            guard !Task.isCancelled else { return }
            session.attach(language: services.language, translator: services.translator)
            session.attach(collector: collector(hasFullAccess: hasFullAccess, services: services))
        }
    }

    /// Only with Full Access, and only once the app has moved the list into the group: opening the
    /// shared store first would create an empty one there and the old list would never move in.
    /// The store is main-actor bound, so it is opened here, once, after the keys and suggestions are up.
    private static func collector(hasFullAccess: Bool, services: Services) -> (any KeyboardCollecting)? {
        guard hasFullAccess,
              FileManager.default.fileExists(atPath: VocabularyStore.groupStoreURL(appGroupID: AppGroup.id).path)
        else { return nil }
        if store == nil { store = try? VocabularyStore.shared(appGroupID: AppGroup.id) }
        return store.map {
            StoreKeyboardCollector(store: $0, language: services.language, native: services.native.minimalIdentifier)
        }
    }

    struct Services: Sendable {
        let language: any LearningLanguage
        let translator: AppleTranslator
        let native: Locale.Language
    }

    /// Languages and translators made so far, by pair. Used off the main thread, so under a lock.
    private final class LoadedServices: @unchecked Sendable {
        private let lock = NSLock()
        private var languages: [String: any LearningLanguage] = [:]
        private var translators: [String: AppleTranslator] = [:]

        func services(hasFullAccess: Bool) -> Services {
            // Without Full Access the shared settings may be unreachable; the default pair is used then.
            let pair = LanguageSettingsStore(defaults: hasFullAccess ? AppGroup.defaults : .standard).pair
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
                return Services(language: language, translator: translator, native: pair.native)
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
