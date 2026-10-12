import SwiftData

/// What a To Learn row shows, read once when the list is fetched: drawing a row decodes no readings and touches no model, so a row stays safe after its
/// entry is deleted and a familiarity change can be shown without refetching.
public struct EntryListItem: Identifiable {
    public let entry: VocabEntry
    public let id: PersistentIdentifier
    public let text: String
    public let pronunciation: String
    public let gloss: String?
    public let sightingCount: Int
    public var familiarity: Familiarity

    public init(_ entry: VocabEntry) {
        self.entry = entry
        id = entry.persistentModelID
        text = entry.text
        let reading = entry.readings.first
        pronunciation = reading?.pronunciation ?? ""
        gloss = reading?.definitions.first
        sightingCount = entry.sightingCount
        familiarity = entry.familiarity
    }
}
