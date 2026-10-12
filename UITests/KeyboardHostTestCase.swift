import XCTest

/// Base for the tests that type on the keyboard inside the app's own test host (`App/Testing/KeyboardTestHost`):
/// one text field that always asks for this keyboard, so Safari and keyboard switching are out of the way.
///
/// The app is launched once per test run and shared by every test; each test starts by pressing the host's
/// reset button, which gives the keyboard a new, empty field (the same thing the system does when the user
/// moves to another field). A test that needs a fresh process calls `relaunch()`. Run with
/// `tools/test.sh keyboard`; a failed test leaves its screen in /tmp/literacy-keyboard-shots.
@MainActor
class KeyboardHostTestCase: XCTestCase {
    private static var sharedApp: XCUIApplication?
    /// Set when the keyboard could not be brought up once: the rest fail at once instead of each waiting too.
    private static var unavailable: String?
    static let shots = URL(fileURLWithPath: "/tmp/literacy-keyboard-shots")

    let hint = "Hold space to search by meaning"
    var app: XCUIApplication { Self.sharedApp! }
    var field: XCUIElement { app.textFields["host-field"] }

    override func setUp() {
        continueAfterFailure = false
        executionTimeAllowance = 60
        try? FileManager.default.createDirectory(at: Self.shots, withIntermediateDirectories: true)
        if let reason = Self.unavailable {
            XCTFail("not run: \(reason)")
            return
        }
        if let running = Self.sharedApp, running.state == .runningForeground {
            let reset = running.buttons["host-reset"]
            XCTAssertTrue(reset.waitForExistence(timeout: 5), "the test host is showing")
            reset.tap()
        } else {
            launch()
        }
        awaitKeyboard()
        XCTAssertEqual(fieldText, "", "the field starts empty")
        XCTAssertFalse(id("typed-line").exists, "nothing is left over from the last test")
        XCTAssertTrue(text(hint).exists, "the bar starts idle")
    }

    /// A failed test leaves what the screen showed and the elements on it, to see why.
    override func tearDown() {
        if (testRun?.totalFailureCount ?? 0) > 0, let app = Self.sharedApp {
            let name = name.components(separatedBy: " ").last?.replacingOccurrences(of: "]", with: "") ?? "test"
            try? XCUIScreen.main.screenshot().pngRepresentation
                .write(to: Self.shots.appendingPathComponent("FAILED-\(name).png"))
            try? app.debugDescription.write(to: Self.shots.appendingPathComponent("FAILED-\(name).txt"),
                                            atomically: true, encoding: .utf8)
        }
    }

    // MARK: Launching

    private func launch() {
        let app = XCUIApplication()
        app.launchArguments += ["-keyboard-test-host"]
        app.launch()
        Self.sharedApp = app
        XCTAssertTrue(self.field.waitForExistence(timeout: 15), "the test host is showing")
    }

    /// A new process: the app is stopped and started again.
    func relaunch() {
        Self.sharedApp?.terminate()
        launch()
        awaitKeyboard()
    }

    /// Waits for this keyboard to be up, idle and finished sliding: a tap during the slide lands on the page
    /// behind it and dismisses the field.
    func awaitKeyboard() {
        let idle = text(hint)
        if !field.exists { return XCTFail("the test host is not showing") }
        if !idle.exists, !app.keyboards.firstMatch.exists { field.tap() }
        let shown = idle.waitForExistence(timeout: 25)
        if !shown {
            Self.unavailable = "the keyboard did not appear; the host offers: \(app.staticTexts["host-modes"].label)"
            XCTFail("the Chinese (Simplified) keyboard is showing; the host offers: \(app.staticTexts["host-modes"].label)")
            return
        }
        settle(idle)
        XCTAssertLessThan(idle.frame.maxY, app.frame.height, "the keyboard is on screen, not parked below it")
    }

    /// Returns once `element` has not moved for two reads 0.1 s apart (at most 4 s).
    func settle(_ element: XCUIElement) {
        var last = CGRect.null
        var steady = 0
        for _ in 0..<40 {
            let frame = element.frame
            steady = frame == last ? steady + 1 : 0
            if steady >= 2 { return }
            last = frame
            Thread.sleep(forTimeInterval: 0.1)
        }
    }

    // MARK: Helpers

    func text(_ label: String) -> XCUIElement { app.staticTexts[label] }
    func id(_ identifier: String) -> XCUIElement { app.descendants(matching: .any)[identifier].firstMatch }

    func point(of label: String) -> CGPoint {
        let frame = text(label).frame
        return CGPoint(x: frame.midX, y: frame.midY)
    }

    /// Taps keys by the middle of their label, as a thumb would; faster and steadier than `tap()` on an element.
    func key(_ label: String) { tap(at: point(of: label)) }

    func tap(at point: CGPoint) {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x, dy: point.y)).tap()
    }

    func typeLetters(_ letters: String) { letters.forEach { key(String($0)) } }

    /// What the field holds, without its placeholder.
    var fieldText: String {
        let value = (field.value as? String) ?? ""
        return value == "Type here" ? "" : value
    }

    func shot(_ name: String) {
        let test = name.replacingOccurrences(of: " ", with: "-")
        let file = Self.shots.appendingPathComponent("\(String(describing: type(of: self)))-\(test).png")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: file)
    }

    func waitFor(_ element: XCUIElement, _ message: String, timeout: TimeInterval = 8) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), message)
    }
}
