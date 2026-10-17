import Foundation

/// Runs work that may never finish, and gives up on it after a time.
enum Deadline {
    /// The work's result, or nil if it has not finished within `timeout`. The waiting caller resumes exactly once;
    /// an answer that arrives after the deadline is dropped. Work that never finishes is abandoned, not awaited.
    static func run<T: Sendable>(within timeout: Duration, _ work: @escaping @Sendable () async -> T) async -> T? {
        let gate = Gate<T>()
        let timer = Task { try? await Task.sleep(for: timeout); gate.finish(nil) }
        defer { timer.cancel() }
        return await withCheckedContinuation { continuation in
            gate.install(continuation)
            Task { gate.finish(await work()) }
        }
    }

    /// Hands one value to one continuation, whichever of the work and the timer comes first.
    private final class Gate<T: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<T?, Never>?
        private var done = false

        func install(_ continuation: CheckedContinuation<T?, Never>) {
            lock.lock(); defer { lock.unlock() }
            if done { continuation.resume(returning: nil) } else { self.continuation = continuation }
        }

        func finish(_ value: T?) {
            lock.lock()
            let waiting = done ? nil : continuation
            done = true
            continuation = nil
            lock.unlock()
            waiting?.resume(returning: value)
        }
    }
}
