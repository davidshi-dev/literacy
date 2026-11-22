import Foundation
import SwiftData

/// A character's stored hook as the hook view shows it.
public struct StoredHook: Sendable, Equatable {
    public let text: String
    /// True if the user wrote or edited it: a new model hook does not replace it.
    public let isEdited: Bool

    public init(text: String, isEdited: Bool) {
        self.text = text
        self.isEdited = isEdited
    }
}

extension StoreWorker {
    func hook(for character: String, language: String, native: String) throws -> StoredHook? {
        noteThread()
        let context = ModelContext(modelContainer)
        return try Self.row(character, language, native, in: context).map { StoredHook(text: $0.text, isEdited: $0.isEdited) }
    }

    /// Stores a model hook unless the user's own edit is there, or `replacingEdit` says they asked for a new one.
    /// Returns what is stored afterwards.
    func saveModelHook(_ text: String, for character: String, language: String, native: String, replacingEdit: Bool, now: Date) throws -> StoredHook {
        noteThread()
        let context = ModelContext(modelContainer)
        if let row = try Self.row(character, language, native, in: context) {
            if row.isEdited && !replacingEdit { return StoredHook(text: row.text, isEdited: true) }
            row.text = text
            row.isEdited = false
            row.updatedAt = now
        } else {
            context.insert(CharacterHook(language: language, character: character, native: native, text: text, isEdited: false, updatedAt: now))
        }
        try context.save()
        return StoredHook(text: text, isEdited: false)
    }

    func saveEditedHook(_ text: String, for character: String, language: String, native: String, now: Date) throws {
        noteThread()
        let context = ModelContext(modelContainer)
        if let row = try Self.row(character, language, native, in: context) {
            row.text = text
            row.isEdited = true
            row.updatedAt = now
        } else {
            context.insert(CharacterHook(language: language, character: character, native: native, text: text, isEdited: true, updatedAt: now))
        }
        try context.save()
    }

    private static func row(_ character: String, _ language: String, _ native: String, in context: ModelContext) throws -> CharacterHook? {
        var query = FetchDescriptor<CharacterHook>(predicate: #Predicate { $0.languageRaw == language && $0.character == character && $0.nativeRaw == native })
        query.fetchLimit = 1
        return try context.fetch(query).first
    }
}

extension VocabularyStore {
    /// The hook kept for `character`, if any. Off the main actor.
    public func hook(for character: String, language: String, native: String) async throws -> StoredHook? {
        try await offMain { try await $0.hook(for: character, language: language, native: native) }
    }

    /// Keeps a model-written hook. A hook the user edited stays unless `replacingEdit` (the user asked for a new one).
    /// Returns the hook now stored.
    @discardableResult
    public func saveModelHook(_ text: String, for character: String, language: String, native: String,
                              replacingEdit: Bool = false) async throws -> StoredHook {
        try await offMain {
            try await $0.saveModelHook(text, for: character, language: language, native: native, replacingEdit: replacingEdit, now: .now)
        }
    }

    /// Keeps the user's own text for the character's hook.
    public func saveEditedHook(_ text: String, for character: String, language: String, native: String) async throws {
        try await offMain { try await $0.saveEditedHook(text, for: character, language: language, native: native, now: .now) }
    }
}
