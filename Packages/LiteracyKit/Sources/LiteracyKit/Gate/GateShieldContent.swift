import Foundation

/// The words on the blocking screen (016-app-gate-practice, Story 2), the one place they are decided. The shield
/// extension only maps this onto the system's shield configuration.
public struct GateShieldContent: Equatable, Sendable {
    public let title: String
    public let subtitle: String
    /// The first meaning; nil while no card was prepared.
    public let primary: String?
    /// Opens the other three meanings; nil while no card was prepared.
    public let secondary: String?

    public init(_ shield: GateShield?) {
        guard let shield else {
            title = "Open Literacy to unlock this app"
            subtitle = "Literacy has no word card ready yet. Open it once, then come back."
            primary = nil
            secondary = nil
            return
        }
        let card = shield.card
        title = card.reading.map { "\(card.word)  \($0)" } ?? card.word
        var lines = [String]()
        if let missed = shield.missed { lines.append("Not quite: it means \(missed).") }
        lines.append("Choose the meaning. \(shield.remaining) more to open the app.")
        subtitle = lines.joined(separator: "\n")
        primary = card.meanings.first
        secondary = "More"
    }
}
