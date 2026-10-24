import Foundation
import os
import Rime

/// Pinyin in, hanzi candidates out, over one librime
/// session. Calls are synchronous and one at a time (a lock), so a key knows its result before the next
/// key; each takes well under a millisecond once the tables are paged in. librime keeps process-wide
/// state: create one decoder at a time.
public final class RimeDecoder: @unchecked Sendable {
    public struct Candidate: Equatable, Sendable {
        public let text: String
    }

    /// What the engine shows after a key: the letters typed so far (split into syllables), the
    /// candidates best first, and the text a key just committed to the field, if any.
    public struct State: Equatable, Sendable {
        public let preedit: String
        public let candidates: [Candidate]
        public let committed: String?
    }

    private static let schema = "literacy_pinyin"
    private static let maxCandidates = 60
    private static let backspace: Int32 = 0xff08
    private static let space: Int32 = 0x20

    private var session: RimeSessionId
    private let userDataDir: URL
    private let sharedDataDir: URL
    private let lock = NSLock()
    /// Opens a session; replaceable so a test can fail it.
    var starter: (UnsafeMutablePointer<RimeApi>, URL, URL) throws -> RimeSessionId = { try RimeDecoder.start($0, sharedDataDir: $1, userDataDir: $2) }
    /// Text of the composition already handed to the field. librime keeps a chosen prefix
    /// inside its composition until everything is chosen, so it is cut off here and on the final commit.
    private var handedOut = ""

    /// The C function table; librime hands out one for the life of the process.
    private var api: UnsafeMutablePointer<RimeApi> { rime_get_api()! }

    /// Opens the compiled tables in `sharedDataDir/build`; `userDataDir` is where learned choices live.
    public init(sharedDataDir: URL, userDataDir: URL) throws {
        guard let api = rime_get_api() else { throw RimeEngine.Failure(step: "rime_get_api") }
        self.sharedDataDir = sharedDataDir
        self.userDataDir = userDataDir
        self.session = try Self.start(api, sharedDataDir: sharedDataDir, userDataDir: userDataDir)
    }

    private static func start(_ api: UnsafeMutablePointer<RimeApi>, sharedDataDir: URL, userDataDir: URL) throws -> RimeSessionId {
        var traits = RimeEngine.traits(sharedDataDir: sharedDataDir, userDataDir: userDataDir)
        api.pointee.setup(&traits)
        api.pointee.initialize(&traits)
        let session = api.pointee.create_session()
        guard session != 0, api.pointee.select_schema(session, schema) else {
            api.pointee.finalize()
            throw RimeEngine.Failure(step: "create_session")
        }
        return session
    }

    /// The tables shipped in this package.
    public static func bundled(userDataDir: URL) throws -> RimeDecoder {
        guard let shared = Bundle.module.url(forResource: "rime", withExtension: nil) else {
            throw RimeEngine.Failure(step: "bundled data")
        }
        return try RimeDecoder(sharedDataDir: shared, userDataDir: userDataDir)
    }

    deinit {
        _ = api.pointee.destroy_session(session)
        api.pointee.finalize()
    }

    /// Letters typed, in order (a-z and the apostrophe).
    public func type(_ letters: String) -> State {
        lock.withLock {
            for scalar in letters.unicodeScalars { _ = api.pointee.process_key(session, Int32(scalar.value), 0) }
            return state()
        }
    }

    public func backspace() -> State {
        lock.withLock {
            _ = api.pointee.process_key(session, Self.backspace, 0)
            return state()
        }
    }

    /// Commits the first candidate.
    public func space() -> State {
        lock.withLock {
            _ = api.pointee.process_key(session, Self.space, 0)
            return state()
        }
    }

    /// Commits the candidate at `index`; the letters it doesn't cover stay in the composition.
    public func choose(_ index: Int) -> State {
        lock.withLock {
            _ = api.pointee.select_candidate(session, index)
            return state()
        }
    }

    /// Forgets every learned choice: the engine is stopped so it holds no file, `emptyUserData` empties the
    /// user-data folder, and a new session starts over it, warmed up like the first one. The composition is
    /// dropped. A start that fails is tried once more, then logged; keys do nothing without a session.
    public func clearLearnedChoices(emptyUserData: () -> Void) {
        lock.withLock {
            _ = api.pointee.destroy_session(session)
            api.pointee.finalize()
            emptyUserData()
            handedOut = ""
            session = restart() ?? 0
            if session != 0 { warmUp() }
        }
    }

    /// Whether the engine has a session to take keys.
    public var isRunning: Bool { lock.withLock { session != 0 } }

    private func restart() -> RimeSessionId? {
        for attempt in 1...2 {
            do { return try starter(api, sharedDataDir, userDataDir) } catch {
                Logger(subsystem: "com.davidshi.literacy", category: "keyboard")
                    .error("pinyin engine restart failed (attempt \(attempt) of 2)")
            }
        }
        return nil
    }

    /// The first key pages the tables in; a throwaway one here keeps that off the first real key.
    private func warmUp() {
        for scalar in "ni".unicodeScalars { _ = api.pointee.process_key(session, Int32(scalar.value), 0) }
        api.pointee.clear_composition(session)
    }

    /// Drops the composition.
    public func reset() {
        lock.withLock {
            api.pointee.clear_composition(session)
            handedOut = ""
        }
    }

    private func state() -> State {
        var committed: String?
        var commit = RimeCommit()
        commit.data_size = Int32(MemoryLayout<RimeCommit>.size - MemoryLayout<Int32>.size)
        if api.pointee.get_commit(session, &commit), let text = commit.text {
            // Everything was chosen: only what the field doesn't have yet.
            let whole = String(cString: text)
            committed = whole.hasPrefix(handedOut) ? String(whole.dropFirst(handedOut.count)) : whole
            handedOut = ""
        }
        _ = api.pointee.free_commit(&commit)

        var preedit = ""
        var context = RimeContext()
        context.data_size = Int32(MemoryLayout<RimeContext>.size - MemoryLayout<Int32>.size)
        if api.pointee.get_context(session, &context), let text = context.composition.preedit {
            preedit = String(cString: text)
        }
        _ = api.pointee.free_context(&context)

        // A chosen prefix shows as hanzi before the letters that are left.
        let chosen = preedit.prefix { !($0.isASCII && ($0.isLetter || $0 == "'")) }
        if chosen.count > handedOut.count, chosen.hasPrefix(handedOut) {
            committed = String(chosen.dropFirst(handedOut.count))
            handedOut = String(chosen)
        }
        preedit = String(preedit.dropFirst(chosen.count)).trimmingCharacters(in: .whitespaces)
        if preedit.isEmpty, !handedOut.isEmpty {
            // The letters that were left are all deleted: nothing remains to compose.
            api.pointee.clear_composition(session)
            handedOut = ""
        }

        var candidates: [Candidate] = []
        var iterator = RimeCandidateListIterator()
        if !preedit.isEmpty, api.pointee.candidate_list_begin(session, &iterator) {
            while candidates.count < Self.maxCandidates, api.pointee.candidate_list_next(&iterator) {
                if let text = iterator.candidate.text { candidates.append(Candidate(text: String(cString: text))) }
            }
            api.pointee.candidate_list_end(&iterator)
        }
        return State(preedit: preedit, candidates: candidates, committed: committed)
    }
}
