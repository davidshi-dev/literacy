import SwiftData

/// What a To Learn row shows, read once when the list is fetched. Drawing a row decodes no readings and touches no model.
/// So a row stays safe after its entry is deleted, it can be built off the main actor, and a familiarity change shows without a refetch.
public struct EntryListItem: Identifiable, Sendable {
    public let id: PersistentIdentifier
    public let text: String
    public let pronunciation: String
    public let gloss: String?
    public let sightingCount: Int
    public var familiarity: Familiarity
    /// The language's level for the word. Nil if it is beyond the list (or the language has none).
    public let level: Int?

    public init(_ entry: VocabEntry, level: Int? = nil) {
        id = entry.persistentModelID
        text = entry.text
        let reading = entry.readings.first
        pronunciation = reading?.pronunciation ?? ""
        gloss = reading?.definitions.first
        sightingCount = entry.sightingCount
        familiarity = entry.familiarity
        self.level = level
    }
}
