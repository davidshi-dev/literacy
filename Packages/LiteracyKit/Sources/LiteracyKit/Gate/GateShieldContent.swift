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

    public init(_ shield: GateShield?) {
        guard let shield else {
            title = "Open Literacy to unlock this app"
            subtitle = "Literacy has no word card ready yet. Open it once, then come back."
            primary = nil
            secondary = nil
            others = []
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

extension Gate {
    /// What a tap does: a meaning answers the card (nil without a card); "More" only opens its choices.
    @discardableResult
    public func tap(_ tap: GateTap, for app: String) -> GateOutcome? {
        switch tap {
        case .primary: answer(choice: 0, for: app)
        case .more(let n): answer(choice: n + 1, for: app)
        case .openMore: nil
        }
    }
}
