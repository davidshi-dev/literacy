import Foundation
import Testing
@testable import LiteracyKit

struct DiagnosticsLogTests {
    func log(maxBytes: Int = 1_000, now: @escaping @Sendable () -> Date = { Date(timeIntervalSince1970: 0) }) -> (DiagnosticsLog, URL) {
        let url = FileManager.default.temporaryDirectory.appending(path: "DiagnosticsLogTests-\(UUID().uuidString)/Library/Diagnostics.log")
        return (DiagnosticsLog(url: url, maxBytes: maxBytes, now: now), url)
    }

    @Test func linesAreStampedInUTCAndKeptInOrder() {
        let (log, _) = log(now: { Date(timeIntervalSince1970: 3_661.25) })
        log.write("alarm ring")
        log.write("alarm firstCard")
        #expect(log.contents == "1970-01-01 01:01:01.250 alarm ring\n1970-01-01 01:01:01.250 alarm firstCard\n")
    }

    @Test func theFileStaysBoundedAndKeepsTheNewestWholeLines() {
        let (log, url) = log(maxBytes: 400)
        for n in 0..<200 { log.write("line \(n)") }
        let kept = log.contents.split(separator: "\n")
        #expect((try? Data(contentsOf: url).count) ?? .max <= 400)
        #expect(kept.last?.hasSuffix("line 199") == true)
        #expect(kept.allSatisfy { $0.contains(" line ") }, "no line is cut in half")
        #expect(kept.count > 5)
    }
}
