import Foundation

/// The user's voice in. `listen` opens the microphone and returns what was said once the user pauses (nil when
/// nothing was heard). Cancelling the task closes the microphone. It throws when listening is not possible
/// (permission refused, no model): the caller then offers typing only.
public protocol SpeechListening: Sendable {
    func listen(language: String) async throws -> String?
}

/// The microphone is refused: it cannot listen, so the talk is typing only (the tutor still speaks).
public struct RefusedSpeechListener: SpeechListening {
    public init() {}
    public func listen(language: String) async throws -> String? { throw CancellationError() }
}

#if DEBUG
/// Scripted listener: call i returns `replies[i]`; `nil` is silence (waits until cancelled, 10 s at most).
public final class FakeSpeechListener: SpeechListening, @unchecked Sendable {
    private let lock = NSLock()
    private let replies: [String?]
    private var _opened = 0
    private var _closedByCancel = 0
    public init(_ replies: [String?]) { self.replies = replies }
    public var opened: Int { lock.withLock { _opened } }
    public var closedByCancel: Int { lock.withLock { _closedByCancel } }

    public func listen(language: String) async throws -> String? {
        let i = lock.withLock { _opened += 1; return _opened - 1 }
        if i < replies.count, let reply = replies[i] { return reply }
        do { try await Task.sleep(for: .seconds(10)) } catch { lock.withLock { _closedByCancel += 1 } }
        return nil
    }
}
#endif
