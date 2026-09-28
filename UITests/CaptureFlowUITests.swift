import UIKit
import XCTest

/// Drives US1–US3 in the simulator: capture → tap passage → save a word → find it in To Learn.
/// The Shortcut trigger itself needs a device; LITERACY_DEBUG_CAPTURE stands in for it.
final class CaptureFlowUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testSaveWordFromScreenshotAppearsInToLearn() throws {
        let app = XCUIApplication()
        app.launchEnvironment["LITERACY_DEBUG_CAPTURE"] = try renderFixture()
        app.launch()

        let passage = app.buttons["今天天气很好"]
        XCTAssertTrue(passage.waitForExistence(timeout: 15), "recognized passage should be tappable")
        passage.tap()

        let word = app.staticTexts["天气"]
        XCTAssertTrue(word.waitForExistence(timeout: 5), "word sheet lists 天气")
        word.tap()
        app.buttons["Save 1"].tap()
        let savedMark = app.descendants(matching: .any)["Saved"]
        if !savedMark.waitForExistence(timeout: 5) { print("TREE\n" + app.debugDescription) }
        XCTAssertTrue(savedMark.exists, "word is marked saved")
        print("TREE\n" + app.debugDescription)

        app.buttons["Done"].tap()
        app.buttons["Close"].tap()

        // First launch shows setup over the list.
        if app.navigationBars["Set up literacy"].waitForExistence(timeout: 3) {
            app.buttons["Done"].tap()
        }
        XCTAssertTrue(app.staticTexts["天气"].waitForExistence(timeout: 5), "saved word is in To Learn")
        XCTAssertTrue(app.staticTexts["Now"].exists, "new words start in the Now tier")
    }

    /// A phone-sized white image with two lines of Chinese, written where the app can read it.
    private func renderFixture() throws -> String {
        let size = CGSize(width: 1206, height: 2622)
        let image = UIGraphicsImageRenderer(size: size, format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }()).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 64), .foregroundColor: UIColor.black]
            ("今天天气很好" as NSString).draw(at: CGPoint(x: 80, y: 500), withAttributes: attrs)
            ("我想喝咖啡" as NSString).draw(at: CGPoint(x: 80, y: 1200), withAttributes: attrs)
        }
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appending(path: "literacy-fixture.png")
        try XCTUnwrap(image.pngData()).write(to: url)
        return url.path
    }
}
