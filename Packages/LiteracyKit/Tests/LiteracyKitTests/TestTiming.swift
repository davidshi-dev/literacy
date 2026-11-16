import Foundation
import os
import Testing
@testable import LiteracyKit

/// The fastest of up to `attempts` timings of `body`, after one untimed warm-up; it stops at the first one
/// within `budget`. The warm-up leaves out first-use cost (a cache or index build), so the budgets are
/// steady-state. Latency-budget tests use this so a scheduling hiccup on a busy machine does not fail them,
/// while a real slowdown, which hits every attempt, still does.
func bestTime(within budget: Duration, attempts: Int = 5, _ body: () throws -> Void) rethrows -> Duration {
    try body()
    var best = Duration.seconds(3600)
    for _ in 0..<attempts {
        let start = ContinuousClock.now
        try body()
        best = min(best, ContinuousClock.now - start)
        if best < budget { break }
    }
    return best
}

/// `bestTime` for an async `body`.
func bestTime(within budget: Duration, attempts: Int = 5, isolation: isolated (any Actor)? = #isolation,
              _ body: () async throws -> Void) async rethrows -> Duration {
    try await body()
    var best = Duration.seconds(3600)
    for _ in 0..<attempts {
        let start = ContinuousClock.now
        try await body()
        best = min(best, ContinuousClock.now - start)
        if best < budget { break }
    }
    return best
}

/// A gate a test holds closed so a fake waits on an event the test controls, not on the clock.
final class Latch: Sendable {
    private let state = OSAllocatedUnfairLock(initialState: (isOpen: false, waiters: [CheckedContinuation<Void, Never>]()))

    func open() {
        let waiters = state.withLock { state -> [CheckedContinuation<Void, Never>] in
            state.isOpen = true
            defer { state.waiters = [] }
            return state.waiters
        }
        waiters.forEach { $0.resume() }
    }

    func wait() async {
        await withCheckedContinuation { continuation in
            let ready = state.withLock { state -> Bool in
                if !state.isOpen { state.waiters.append(continuation) }
                return state.isOpen
            }
            if ready { continuation.resume() }
        }
    }
}

/// Polls up to `seconds` for `condition`; returns whether it holds.
@MainActor
func eventually(_ what: String, seconds: Double = 2, _ condition: () -> Bool) async -> Bool {
    for _ in 0..<Int(seconds * 100) where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
    return condition()
}

/// Returns once `condition` holds, checked after every update `capture` reports. Fails after `timeout`
/// (a stuck capture), which is a safety net and not something the test relies on.
@MainActor
func waitForUpdate(of capture: CaptureSession, timeout: Duration = .seconds(15),
                   until condition: @escaping @MainActor () -> Bool) async throws {
    guard !condition() else { return }
    let previous = capture.onUpdate
    defer { capture.onUpdate = previous }
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
        var finished = false
        let limit = Task {
            try? await Task.sleep(for: timeout)
            guard !finished else { return }
            finished = true
            continuation.resume(throwing: TimeoutError())
        }
        capture.onUpdate = {
            previous?()
            guard !finished, condition() else { return }
            finished = true
            limit.cancel()
            continuation.resume()
        }
    }
}
