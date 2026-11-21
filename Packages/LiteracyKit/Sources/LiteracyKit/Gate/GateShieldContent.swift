import Foundation

/// The words on the blocking screen (016-app-gate-practice, Story 2), the one place they are decided. The shield
/// extension only maps this onto the system's shield configuration.
public struct GateShieldContent: Equatable, Sendable {
    public let title: String
    public let subtitle: String
    /// "Yes"; nil while no card was prepared.
    public let primary: String?
    /// "No"; nil while no card was prepared.
    public let secondary: String?

    public init(_ shield: GateShield?, unlockFailed: Bool = false, lockedUntil: Date? = nil) {
        if !unlockFailed, let lockedUntil {   // five wrong answers in a row: no card is drawn until the lock ends
            title = "Locked for guessing"
            subtitle = "\(GateAppState.wrongRunLimit) wrong answers in a row. Try again at \(lockedUntil.formatted(date: .omitted, time: .shortened))."
            primary = nil
            secondary = nil
            return
        }
        guard !unlockFailed, let shield else {
            title = unlockFailed ? "This app couldn't be opened" : "No cards ready"
            subtitle = unlockFailed ? "Open Literacy to fix app blocking." : "Open Literacy once to prepare cards, then come back."
            primary = nil
            secondary = nil
            return
        }
        let card = shield.card
        title = card.word
        var lines = [String]()
        if let missed = shield.missed { lines.append("Not quite: it means \(missed).") }
        lines.append("Does it mean \(card.shown)?")
        lines.append("\(shield.remaining) more to open the app.")
        subtitle = lines.joined(separator: "\n")
        primary = "Yes"
        secondary = "No"
    }
}

/// A tap on the blocking screen's buttons, as the shield action maps it from the system's callback.
public enum GateTap: Equatable, Sendable {
    case yes
    case no
}
