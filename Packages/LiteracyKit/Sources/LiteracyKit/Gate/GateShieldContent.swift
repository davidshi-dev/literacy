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
    /// The other three meanings, the choices "More" opens; empty while no card was prepared.
    public let others: [String]

    public init(_ shield: GateShield?, unlockFailed: Bool = false) {
        guard !unlockFailed, let shield else {
            title = unlockFailed ? "This app couldn't be opened" : "No cards ready"
            subtitle = unlockFailed ? "Open Literacy to fix app blocking." : "Open Literacy once to prepare cards, then come back."
            primary = nil
            secondary = nil
            others = []
            return
        }
        let card = shield.card
        title = card.word
        var lines = [String]()
        if let missed = shield.missed { lines.append("Not quite: it means \(missed).") }
        lines.append("Choose the meaning. \(shield.remaining) more to open the app.")
        subtitle = lines.joined(separator: "\n")
        primary = card.meanings.first
        secondary = "More"
        others = Array(card.meanings.dropFirst())
    }
}

/// A tap on the blocking screen's buttons, as the shield action maps it from the system's callback.
public enum GateTap: Equatable, Sendable {
    /// The first meaning.
    case primary
    /// "More" itself, which opens its choices.
    case openMore
    /// The nth of `GateShieldContent.others`.
    case more(Int)
}
