import Foundation
import Testing
@testable import LiteracyKit

struct WordLinkTests {
    @Test("a word's link round-trips, with non-ASCII and reserved characters", arguments: ["你好", "a&b=c#d ?e/f", "café"])
    func roundTrip(text: String) {
        let link = WordLink(language: "zh-Hans", native: "en", text: text)
        #expect(WordLink(url: link.url) == link)
    }

    @Test("a malformed or foreign link is nil")
    func foreign() throws {
        #expect(WordLink(url: try #require(URL(string: "https://example.com/word?language=zh-Hans&native=en&text=x"))) == nil)
        #expect(WordLink(url: try #require(URL(string: "literacy://word?language=zh-Hans"))) == nil)
        #expect(WordLink(url: try #require(URL(string: "literacy://other?language=a&native=b&text=c"))) == nil)
        #expect(WordLink(url: try #require(URL(string: "literacy://word?language=a&native=b&text="))) == nil)
    }
}
