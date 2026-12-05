import Testing
@testable import LiteracyKit

@Suite struct PauseRuleTests {
    @Test func silenceNeverClosesBeforeMax() {
        var r = PauseRule(pause: 1.5, maxSeconds: 30, began: 0)
        let c1 = r.shouldClose(text: "", now: 29); #expect(!c1)
        let c2 = r.shouldClose(text: "", now: 30); #expect(c2)
    }
    @Test func closesAfterPauseFollowingWords() {
        var r = PauseRule(pause: 1.5, maxSeconds: 30, began: 0)
        let c3 = r.shouldClose(text: "你", now: 2); #expect(!c3)
        let c4 = r.shouldClose(text: "你好", now: 3); #expect(!c4)
        let c5 = r.shouldClose(text: "你好", now: 4.4); #expect(!c5)
        let c6 = r.shouldClose(text: "你好", now: 4.5); #expect(c6)
    }
}
