import Testing
@testable import LiteracyKit

@Suite struct PassageOrderTests {
    @Test func wordsComeInTheOrderTheyAppearAndARepeatedWordOnce() {
        #expect(PassageOrder.words(["天气", "今天", "天气", "很好"], in: "今天天气很好") == ["今天", "天气", "很好"])
    }

    @Test func aWordNotInTheTextGoesLast() {
        #expect(PassageOrder.words(["x", "好", "你"], in: "你好") == ["你", "好", "x"])
    }

    @Test func pickingStopsAtTheServersCaps() {
        let hundred = (0..<100).map { "w\($0)" }
        #expect(WordReport.canPick("a", among: Array(hundred.prefix(99))))
        #expect(!WordReport.canPick("a", among: hundred))
        // 10 words of 99 units use 990 of the 1000: 10 more fit, 11 do not.
        let long = Array(repeating: String(repeating: "字", count: 99), count: 10)
        #expect(!WordReport.canPick(String(repeating: "字", count: 11), among: long))
        #expect(WordReport.canPick(String(repeating: "字", count: 10), among: long))
        #expect(!WordReport.canPick(String(repeating: "字", count: 101), among: []))
        #expect(WordReport.canPick(String(repeating: "字", count: 100), among: []))
    }
}
