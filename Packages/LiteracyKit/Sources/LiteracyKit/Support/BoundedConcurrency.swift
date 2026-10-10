import Foundation

/// Runs async work over a list with at most `limit` items in flight (001-screenshot-translate-and-capture FR-051,
/// 008-recognition-quality FR-027): the one place crops and re-reads are bounded.
enum BoundedConcurrency {
    /// Runs `work` for every item, at most `limit` at a time, and hands each result to `each` (in the
    /// caller's task, one at a time) as it finishes. A cancelled caller stops starting new work.
    static func run<Item: Sendable, Output: Sendable>(
        _ items: [Item], limit: Int,
        _ work: @escaping @Sendable (Item) async -> Output,
        each: (Output) async -> Void
    ) async {
        await withTaskGroup(of: Output.self) { group in
            var pending = items.makeIterator()
            func startNext() -> Bool {
                guard !Task.isCancelled, let item = pending.next() else { return false }
                group.addTask { await work(item) }
                return true
            }
            for _ in 0..<limit where !startNext() { break }
            for await output in group {
                await each(output)
                _ = startNext()
            }
        }
    }

    /// `run`, with the results in the items' order.
    static func map<Item: Sendable, Output: Sendable>(
        _ items: [Item], limit: Int, _ work: @escaping @Sendable (Item) async -> Output
    ) async -> [Output] {
        var results: [(Int, Output)] = []
        await run(Array(items.enumerated()), limit: limit, { ($0.offset, await work($0.element)) },
                  each: { results.append($0) })
        return results.sorted { $0.0 < $1.0 }.map(\.1)
    }
}
