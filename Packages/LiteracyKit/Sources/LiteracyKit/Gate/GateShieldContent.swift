import Foundation

/// The words on the blocking screen. This is the one place that decides them. The shield
/// extension only maps this to the system's shield configuration.
public struct GateShieldContent: Equatable, Sendable {
    public let title: String
    public let subtitle: String
    /// "Yes". Nil if no card is prepared.
    public let primary: String?
    /// "No". Nil if no card is prepared.
    public let secondary: String?

    public init(_ shield: GateShield?, unlockFailed: Bool = false, lockedUntil: Date? = nil) {
        if !unlockFailed, let lockedUntil {   // five wrong answers in a row: no card shows until the lock ends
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
        if let missed = shield.missed {
            lines.append("Not quite: \(shield.missedReading.map { "\($0) means" } ?? "it means") \(missed).")
        }
        lines.append("Does it mean \(card.shown)?")
        lines.append("\(shield.remaining) more to open the app.")
        subtitle = lines.joined(separator: "\n")
        primary = "Yes"
        secondary = "No"
    }
}

/// A tap on a button of the blocking screen, as the shield action maps it from the system's callback.
public enum GateTap: Equatable, Sendable {
    case yes
    case no
}
