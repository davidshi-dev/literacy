import Foundation
import KeyboardTyping
import RimeEngine

/// librime behind `ReadingDecoding`: the typing mode never sees the engine.
public final class RimeReadingDecoder: ReadingDecoding, @unchecked Sendable {
    private let engine: RimeDecoder

    public init(engine: RimeDecoder) { self.engine = engine }

    /// The tables shipped with the package; `userDataDir` holds the learned choices.
    public static func bundled(userDataDir: URL) throws -> RimeReadingDecoder {
        RimeReadingDecoder(engine: try RimeDecoder.bundled(userDataDir: userDataDir))
    }

    public func type(_ letters: String) -> DecodedState { Self.decoded(engine.type(letters)) }
    public func backspace() -> DecodedState { Self.decoded(engine.backspace()) }
    public func space() -> DecodedState { Self.decoded(engine.space()) }
    public func choose(_ index: Int) -> DecodedState { Self.decoded(engine.choose(index)) }
    public func reset() { engine.reset() }
    public var isRunning: Bool { engine.isRunning }
    public func clearLearnedChoices(emptyUserData: () -> Void) { engine.clearLearnedChoices(emptyUserData: emptyUserData) }

    private static func decoded(_ state: RimeDecoder.State) -> DecodedState {
        DecodedState(preedit: state.preedit, candidates: state.candidates.map(\.text), committed: state.committed)
    }
}
