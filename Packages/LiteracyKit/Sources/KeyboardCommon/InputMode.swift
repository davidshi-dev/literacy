import Foundation
import LiteracyKit

/// What `KeyboardInput` needs from whatever is receiving the keys.
@MainActor
public protocol KeyEntering: AnyObject {
    /// A letter joins the composition.
    func type(_ text: String)
    func space() -> HostEdit?
    func backspace() -> HostEdit?
    func returnKey() -> HostEdit
    /// A number or symbol key.
    func symbol(_ text: String) -> [HostEdit]
    /// The keyboard appears for a field: nothing composed.
    func reset()
}

/// Something the bar says besides candidates (004-keyboard-translate-and-capture FR-006, FR-018).
public enum BarNotice: Equatable, Sendable {
    case translationUnavailable
    case notSaving
}

/// One keyboard mode: typing by reading aid, or search by meaning. A mode owns its composition and the
/// candidates for it, and the bar and list draw them. A mode never refers to another mode (FR-050).
@MainActor
public protocol InputMode: KeyEntering {
    var composition: String { get }
    /// The candidates or suggestions for the composition, best first.
    var items: [BarItem] { get }
    /// Work for the composition is still running: the bar shows a spinner.
    var isWorking: Bool { get }
    var notice: BarNotice? { get }
    /// Set by an insertion that collected words, for the brief "new word" marker (FR-017).
    var lastCollection: CollectionSummary? { get }
    /// A tap on an item: the text to insert now. The rest of the composition stays (typing) or is
    /// cleared (search).
    func choose(_ item: BarItem) -> String
    /// What an item means in the user's language, for a long press: its definitions, or a translation. Empty
    /// when nothing is known.
    func explain(_ item: BarItem) async -> [String]
}

/// What a long press on a candidate or suggestion found (004-keyboard-translate-and-capture FR-008).
public enum Meaning: Equatable, Sendable {
    /// The translation is being asked for.
    case lookingUp
    /// Nothing is known for it.
    case unavailable
    /// Its definitions, or its translation.
    case found([String])
}
