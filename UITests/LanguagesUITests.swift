import XCTest

/// Spec 005 on a phone set to Chinese (the app's own locale is set by launch arguments): app text and
/// language names stay English, and the native language can be changed. The language list is the UI tests'.
final class LanguagesUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testChooseNativeLanguageOnChinesePhone() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
                                "-setupComplete", "YES", "-uitest-catalog", "on", "-language.native", "en", "-language.fellBack", "NO"]
        app.launch()

        app.buttons["More"].tap()
        app.buttons["Languages"].tap()
        XCTAssertTrue(text(app, "I'm learning, Chinese (Simplified)").waitForExistence(timeout: 5), "learning language shown")
        XCTAssertTrue(app.buttons["My language, English"].exists, "native defaults to English, not the phone's Chinese")
        XCTAssertFalse(text(app, "set back to English").exists, "no false fallback notice")
        attach(app, "Languages")

        app.buttons["My language, English"].tap()
        let french = app.buttons["French"]
        XCTAssertTrue(french.waitForExistence(timeout: 10), "French is offered")
        XCTAssertFalse(app.buttons["Chinese"].exists, "the learning language isn't offered")
        attach(app, "My language")

        french.tap()
        XCTAssertTrue(app.buttons["My language, French"].waitForExistence(timeout: 5), "choice saved")
        XCTAssertTrue(text(app, "Definitions in English").exists, "definitions language is labelled")
        attach(app, "French chosen")
    }

    private func text(_ app: XCUIApplication, _ fragment: String) -> XCUIElement {
        app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", fragment)).firstMatch
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
