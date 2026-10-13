import Foundation
import os
import Testing
@testable import LiteracyKit

/// 001-screenshot-translate-and-capture FR-051, 008-recognition-quality FR-027: crops and re-reads run at most 4 at a time.
struct BoundedConcurrencyTests {
    /// Counts how many workers run at once.
    final class Gauge: Sendable {
        private let lock = OSAllocatedUnfairLock(initialState: (running: 0, peak: 0))
        var peak: Int { lock.withLock { $0.peak } }
        func work() async {
            lock.withLock { $0.running += 1; $0.peak = max($0.peak, $0.running) }
            try? await Task.sleep(for: .milliseconds(20))
            lock.withLock { $0.running -= 1 }
        }
    }

    @Test func neverRunsMoreThanTheLimitAtOnceAndReachesIt() async {
        let gauge = Gauge()
        let results = await BoundedConcurrency.map(Array(0..<12), limit: 4) { n in
            await gauge.work()
            return n * 2
        }
        #expect(gauge.peak == 4)
        #expect(results == (0..<12).map { $0 * 2 })
    }

    @Test func eachResultIsHandedOverAsItFinishes() async {
        let order = OSAllocatedUnfairLock(initialState: [Int]())
        await BoundedConcurrency.run([300, 10], limit: 2, { ms in
            try? await Task.sleep(for: .milliseconds(ms))
            return ms
        }, each: { ms in order.withLock { $0.append(ms) } })
        #expect(order.withLock { $0 } == [10, 300])
    }

    @Test func stopsStartingWorkOnceCancelled() async {
        let started = OSAllocatedUnfairLock(initialState: 0)
        let task = Task {
            await BoundedConcurrency.map(Array(0..<50), limit: 2) { _ in
                started.withLock { $0 += 1 }
                try? await Task.sleep(for: .seconds(10))
            }
        }
        try? await Task.sleep(for: .milliseconds(50))
        task.cancel()
        _ = await task.value
        #expect(started.withLock { $0 } < 50)
    }
}
