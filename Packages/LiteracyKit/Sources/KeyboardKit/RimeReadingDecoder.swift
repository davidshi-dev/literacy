import Foundation
import KeyboardTyping
import RimeEngine

/// librime behind `ReadingDecoding`: the typing mode never sees the engine (004-keyboard-translate-and-capture
/// FR-039–FR-043).
public final class RimeReadingDecoder: ReadingDecoding, @unchecked Sendable {
    private let engine: RimeDecoder

    public init(engine: RimeDecoder) { self.engine = engine }

    /// The tables shipped with the package; `userDataDir` holds the learned choices (FR-051).
    public static func bundled(userDataDir: URL) throws -> RimeReadingDecoder {
        RimeReadingDecoder(engine: try RimeDecoder.bundled(userDataDir: userDataDir))
    }

    public func type(_ letters: String) -> DecodedState { Self.decoded(engine.type(letters)) }
    public func backspace() -> DecodedState { Self.decoded(engine.backspace()) }
    public func space() -> DecodedState { Self.decoded(engine.space()) }
    public func choose(_ index: Int) -> DecodedState { Self.decoded(engine.choose(index)) }
    public func reset() { engine.reset() }

    private static func decoded(_ state: RimeDecoder.State) -> DecodedState {
        DecodedState(preedit: state.preedit, candidates: state.candidates.map(\.text), committed: state.committed)
    }
}
