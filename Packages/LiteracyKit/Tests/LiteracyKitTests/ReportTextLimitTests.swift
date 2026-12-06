import Testing
@testable import LiteracyKit

@Suite struct ReportTextLimitTests {
    @Test func counterShowsFrom1800() {
        #expect(!ReportTextLimit.showsCounter(1_799))
        #expect(ReportTextLimit.showsCounter(1_800))
    }

    @Test func atTheLimitNothingIsCut() {
        var l = ReportTextLimit()
        let t = String(repeating: "a", count: FeedbackReport.textLimit)
        let r = l.apply(t)
        #expect(r.text == t && !r.cut && !l.wasCut)
    }

    @Test func pastTheLimitIsCutAndNoted() {
        var l = ReportTextLimit()
        let r = l.apply(String(repeating: "a", count: FeedbackReport.textLimit + 100))
        #expect(r.text.count == FeedbackReport.textLimit && r.cut && l.wasCut)
        _ = l.apply(String(repeating: "a", count: FeedbackReport.textLimit - 1))
        #expect(!l.wasCut)
    }
}
