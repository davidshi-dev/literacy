import Foundation

/// What a decoder shows after a key: the letters typed so far (split into syllables), the candidates best
/// first, and the text a key just committed to the field, if any.
public struct DecodedState: Equatable, Sendable {
    public let preedit: String
    public let candidates: [String]
    public let committed: String?

    public init(preedit: String, candidates: [String], committed: String?) {
        self.preedit = preedit
        self.candidates = candidates
        self.committed = committed
    }
}

/// Reading aid in, learning-language text out. Calls are synchronous: a key knows its result before the
/// next key. The keyboard gives one in once it has loaded (librime for Chinese).
public protocol ReadingDecoding: AnyObject, Sendable {
    func type(_ letters: String) -> DecodedState
    func backspace() -> DecodedState
    /// Commits the first candidate.
    func space() -> DecodedState
    /// Commits the candidate at `index`; letters it doesn't cover stay in the composition.
    func choose(_ index: Int) -> DecodedState
    func reset()
    /// False once the engine has no session (its restarts failed): the keyboard then types the letters as typed.
    var isRunning: Bool { get }
}

extension ReadingDecoding {
    public var isRunning: Bool { true }
}
