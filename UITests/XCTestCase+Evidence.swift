import XCTest

/// What every UI test base class shares: waiting for an element to be still, and leaving screens behind in
/// `/tmp/literacy-keyboard-shots`, which `tools/test.sh` clears before a run and `docs/testing.md` names as the evidence.
extension XCTestCase {
    static let shots = URL(fileURLWithPath: "/tmp/literacy-keyboard-shots")

    /// Returns once `element` has not moved for two reads 0.1 s apart, or after `timeout` seconds.
    func settle(_ element: XCUIElement, timeout: TimeInterval = 4) {
        var last = CGRect.null
        var steady = 0
        for _ in 0..<Int(timeout * 10) {
            let frame = element.frame
            steady = frame == last ? steady + 1 : 0
            if steady >= 2 { return }
            last = frame
            Thread.sleep(forTimeInterval: 0.1)
        }
    }

    /// Fails at the calling line unless `element` appears within `timeout` seconds.
    func waitFor(_ element: XCUIElement, _ message: String = "", timeout: TimeInterval = 8, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), message, file: file, line: line)
    }

    /// `waitFor`, then taps `element`.
    func tapWhenShown(_ element: XCUIElement, _ message: String = "", timeout: TimeInterval = 8, file: StaticString = #filePath, line: UInt = #line) {
        waitFor(element, message, timeout: timeout, file: file, line: line)
        element.tap()
    }

    /// The screen as `<TestClass>-<name>.png`.
    func shot(_ name: String) {
        try? FileManager.default.createDirectory(at: Self.shots, withIntermediateDirectories: true)
        let file = Self.shots.appendingPathComponent("\(String(describing: type(of: self)))-\(name.replacingOccurrences(of: " ", with: "-")).png")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: file)
    }

    /// A failed test leaves what the screen showed and the elements on it, to see why. Call from `tearDown`.
    func saveFailureEvidence(of app: XCUIApplication?) {
        guard (testRun?.totalFailureCount ?? 0) > 0 else { return }
        try? FileManager.default.createDirectory(at: Self.shots, withIntermediateDirectories: true)
        let name = name.components(separatedBy: " ").last?.replacingOccurrences(of: "]", with: "") ?? "test"
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: Self.shots.appendingPathComponent("FAILED-\(name).png"))
        try? app?.debugDescription.write(to: Self.shots.appendingPathComponent("FAILED-\(name).txt"), atomically: true, encoding: .utf8)
    }
}
