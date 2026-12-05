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

    /// The source app in front: the home screen stands in for it. Each wait is bounded.
    func backgroundAndReturn(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10), "the app went to the background", file: file, line: line)
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10), "the app is back in front", file: file, line: line)
    }

    /// Taps a bottom-bar button and waits for the navigation bar it opens.
    func open(tab: String, title: String, in app: XCUIApplication, timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) {
        tapWhenShown(app.buttons[tab], "the \(tab) button is in the bottom bar", timeout: timeout, file: file, line: line)
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5), "\(title) opened", file: file, line: line)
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

extension XCUIApplication {
    /// The usual audit. A text-clipped issue that names no element is ignored (it shifts between runs); one that names an element fails.
    func auditIgnoringUnnamedClip() throws {
        try performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .textClipped]) { issue in
            if issue.auditType == .textClipped && issue.element == nil { return true }
            XCTFail("\(issue.compactDescription): \(issue.element?.label ?? "?") [\(issue.element?.identifier ?? "")] \(issue.element?.frame ?? .zero)")
            return true
        }
    }
}

extension XCTestCase {
    /// A word's detail keeps Delete word in its toolbar "…" menu.
    func tapWordAction(_ app: XCUIApplication, _ item: String) {
        tapWhenShown(app.buttons["Word actions"], "the detail has its menu", timeout: 10)
        tapWhenShown(app.buttons[item], timeout: 5)
    }
}
