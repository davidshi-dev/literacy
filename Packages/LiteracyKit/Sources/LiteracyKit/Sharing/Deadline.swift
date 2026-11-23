import Foundation

/// Runs work that may never finish, and stops waiting after a time.
enum Deadline {
    /// The work's result, or nil if it has not finished within `timeout`. The waiting caller resumes once, at the first of
    /// the work, the timer or cancellation (which throws). An answer that arrives after the deadline is dropped. Work that
    /// never finishes, or ignores cancellation, is abandoned, not awaited (a task group would wait for it).
    static func run<T: Sendable>(within timeout: Duration, _ work: @escaping @Sendable () async throws -> T) async throws -> T? {
        let gate = Gate<T>()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<T?, Error>) in
                gate.set(c)
                gate.track(Task { do { gate.finish(.success(try await work())) } catch { gate.finish(.failure(error)) } })
                gate.track(Task { try? await Task.sleep(for: timeout); gate.finish(.success(nil)) })
            }
        } onCancel: { gate.finish(.failure(CancellationError())) }
    }

    /// Hands one result to one continuation, whichever of the work, the timer and cancellation comes first.
    private final class Gate<T: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<T?, Error>?
        private var tasks: [Task<Void, Never>] = []
        private var result: Result<T?, Error>?

        /// Finished already (cancelled before the continuation existed): resume at once.
        func set(_ c: CheckedContinuation<T?, Error>) {
            lock.lock()
            if let result { lock.unlock(); c.resume(with: result); return }
            continuation = c; lock.unlock()
        }

        func track(_ t: Task<Void, Never>) {
            lock.lock(); tasks.append(t); let cancel = result != nil; lock.unlock()
            if cancel { t.cancel() }
        }

        func finish(_ outcome: Result<T?, Error>) {
            lock.lock()
            if result != nil { lock.unlock(); return }
            result = outcome
            let c = continuation, all = tasks
            continuation = nil
            lock.unlock()
            all.forEach { $0.cancel() }
            c?.resume(with: outcome)
        }
    }
}
