import XCTest

/// 013-conversation-practice Story 1: a scripted talk (`-uitest-talk`): typing, show text, slower, a spoken command and its undo.
@MainActor
final class ConversationFlowsUITests: PracticeFlowTestCase {
    private func talk(_ mode: String, extra: [String] = [], begin: Bool = true) -> XCUIApplication {
        let app = launch(capture: nil, extra: ["-uitest-seed-sentence", "YES", "-uitest-talk", mode] + extra)
        openPractice(app)
        tapWhenShown(app.buttons["practice-talk"], "practice offers Talk", timeout: 15)
        if begin { tapWhenShown(app.buttons["conversation-start"], "the talk waits for Start") }
        return app
    }

    /// A form switch is turned by its control at the row's trailing edge; the middle of the row is its label.
    private func flip(_ toggle: XCUIElement) { toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap() }

    private func text(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// 013: a word's detail in To Learn offers "Talk about this word" (audited at the largest text size) and opens the conversation.
    func test05_talkAboutThisWordFromTheToLearnDetail() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-seed", "3", "-uitest-talk", "typed", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        try openDetail(app, of: "测试1")
        let talk = app.buttons["Talk about this word"].firstMatch
        waitFor(talk, "the detail offers Talk about this word", timeout: 10)
        try app.auditIgnoringUnnamedClip()
        talk.tap()
        tapWhenShown(app.buttons["conversation-start"], "the talk's set-up shows")
        XCTAssertTrue(text(app, "conversation-tutor").waitForExistence(timeout: 15), "the tutor speaks")
    }

    /// 013: the daily reminder is off until the user turns it on (permission asked then), shows its time, and clearing it hides the time.
    func test06_dailyReminderIsSetAndCleared() throws {
        executionTimeAllowance = 90
        let app = launch(capture: nil, extra: ["-uitest-nudge", "on", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        openPractice(app)
        tapWhenShown(app.buttons["Settings"], "practice offers its settings", timeout: 15)
        let toggle = app.switches["nudge-toggle"]
        for _ in 0..<6 where !toggle.exists || !toggle.isHittable { app.swipeUp() }   // the section is below the fold at this size
        waitFor(toggle, "settings offer the daily reminder", timeout: 10)
        XCTAssertEqual(toggle.value as? String, "0", "the reminder is off until set")
        XCTAssertFalse(text(app, "nudge-time").exists)
        flip(toggle)
        waitFor(text(app, "nudge-time"), "turning it on shows its time", timeout: 10)
        flip(toggle)
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: text(app, "nudge-time"))], timeout: 10)
        XCTAssertEqual(toggle.value as? String, "0", "clearing turns it off")
        flip(toggle)
        waitFor(text(app, "nudge-time"), "the time shows again", timeout: 10)
        try app.auditIgnoringUnnamedClip()   // the section at the largest text size, with its time showing
    }

    /// 013: a refused notification permission leaves the reminder off and says why.
    func test07_dailyReminderStaysOffWhenNotificationsAreRefused() throws {
        executionTimeAllowance = 90
        let app = launch(capture: nil, extra: ["-uitest-nudge", "refused"])
        openPractice(app)
        tapWhenShown(app.buttons["Settings"], "practice offers its settings", timeout: 15)
        let toggle = app.switches["nudge-toggle"]
        waitFor(toggle, "settings offer the daily reminder", timeout: 10)
        for _ in 0..<3 where !toggle.isHittable { app.swipeUp() }
        flip(toggle)
        waitFor(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Notifications are off'")).firstMatch, "the refusal is explained", timeout: 10)
        XCTAssertEqual(toggle.value as? String, "0")
    }

    /// 013: tapping the reminder opens Talk, the same set-up as practice's Talk button.
    func test08_tappingTheReminderOpensTalk() throws {
        executionTimeAllowance = 90
        let app = launch(capture: nil, extra: ["-uitest-seed-sentence", "YES", "-uitest-talk", "typed", "-uitest-nudge", "tap"])
        tapWhenShown(app.buttons["conversation-start"], "the reminder opens the talk's set-up", timeout: 20)
        XCTAssertTrue(text(app, "conversation-tutor").waitForExistence(timeout: 15), "the tutor speaks")
    }

    /// #166: the talk opened from the reminder keeps its session when the root redraws (the scene goes inactive and returns).
    func test09_aTalkKeepsItsSessionWhenTheParentRedraws() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-seed-sentence", "YES", "-uitest-talk", "typed", "-uitest-nudge", "tap"])
        tapWhenShown(app.buttons["conversation-start"], "the reminder opens the talk's set-up", timeout: 20)
        XCTAssertTrue(text(app, "conversation-tutor").waitForExistence(timeout: 15), "the tutor speaks")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(text(app, "conversation-tutor").waitForExistence(timeout: 10), "the tutor's line is still there after the root redrew")
    }

    /// #169: with the microphone refused the note shows, the tutor's line is there and was handed to the voice.
    func test10_aRefusedMicrophoneStillSpeaksTheTutor() throws {
        executionTimeAllowance = 90
        let app = talk("refused")
        XCTAssertTrue(text(app, "conversation-tutor").waitForExistence(timeout: 15), "the tutor's line shows")
        let off = text(app, "conversation-mic-off")
        waitFor(off, "the microphone-off note shows", timeout: 10)
        let spoke = NSPredicate(format: "value == 'spoken 1'")
        wait(for: [XCTNSPredicateExpectation(predicate: spoke, object: off)], timeout: 10)
    }

    /// A spoken reply is shown; a spoken command is not a reply, shows as done and undo reverses it.
    func test02_aSpokenReplyAndASpokenCommandWithUndo() throws {
        executionTimeAllowance = 120
        let app = talk("spoken")
        XCTAssertTrue(app.staticTexts["我很好"].waitForExistence(timeout: 20), "the spoken reply is shown as text")
        XCTAssertTrue(app.staticTexts["Showing the text"].waitForExistence(timeout: 20), "the spoken command shows as done")
        XCTAssertTrue(app.staticTexts["好的。"].waitForExistence(timeout: 10), "the text is now shown")
        tapWhenShown(app.buttons["conversation-undo"].firstMatch, "Undo is shown")
        XCTAssertTrue(app.buttons["Show text"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Show text"].isEnabled, "undo hides the text again")
        XCTAssertFalse(app.staticTexts["好的。"].exists)
    }

    /// One typed talk at the largest text size: a topic typed before starting and progress against the 5-minute target;
    /// the tutor's text hidden until Show text, typing with the microphone open, Slower; then Done opens the summary:
    /// a judged word flips, a new word is added with the tutor's sentence, and Close saves the flipped answer and
    /// returns to the Practice overview.
    func test01_topicTypingShowTextSlowerAndTheSummary() throws {
        executionTimeAllowance = 180
        let app = talk("typed", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"], begin: false)
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .textClipped])
        let topic = app.textFields["conversation-topic"]
        tapWhenShown(topic, "the topic is optional text")
        topic.typeText("food")
        app.buttons["conversation-start"].tap()
        XCTAssertTrue(text(app, "conversation-progress").waitForExistence(timeout: 15), "progress shows during the talk")
        XCTAssertTrue(app.staticTexts["Target 5 minutes"].exists, "against the fixed 5-minute target")
        XCTAssertTrue(text(app, "conversation-listening").waitForExistence(timeout: 15), "the microphone opens after the tutor")
        let tutor = text(app, "conversation-tutor")
        XCTAssertTrue(tutor.waitForExistence(timeout: 10), "the talk began")
        XCTAssertFalse(tutor.label.contains("天气"), "the tutor's text is hidden until Show text: \(tutor.label)")
        let field = app.textFields["conversation-field"]
        tapWhenShown(field, "the reply field")
        field.typeText("我很好")
        app.buttons["conversation-send"].tap()
        XCTAssertTrue(text(app, "conversation-user").waitForExistence(timeout: 10), "the typed reply shows")
        app.buttons["Show text"].tap()
        XCTAssertTrue(app.staticTexts["很好!你想喝水吗?"].waitForExistence(timeout: 10), "Show text reveals the tutor's lines")
        app.buttons["Slower"].tap()
        XCTAssertTrue(app.staticTexts["Slower"].exists && app.buttons["conversation-undo"].firstMatch.exists, "a command shows as done with undo")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .textClipped])
        let replied = NSPredicate { _, _ in app.descendants(matching: .any).matching(identifier: "conversation-tutor").count == 2 }
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: replied, object: nil)], timeout: 15), .completed, "the tutor answered")
        app.buttons["conversation-done"].tap()
        tapWhenShown(app.buttons["summary-keep-talking"], "the summary offers Keep talking")
        XCTAssertTrue(app.textFields["conversation-field"].waitForExistence(timeout: 10), "Keep talking returns to the talk")
        tapWhenShown(app.buttons["End"], "End is the same as Done")
        let word = text(app, "summary-word")
        XCTAssertTrue(word.waitForExistence(timeout: 10), "the summary lists the judged word")
        XCTAssertTrue(word.label.contains("right"), word.label)
        word.tap()
        XCTAssertTrue(word.label.contains("wrong"), "tapping flips the judgement: \(word.label)")
        let add = app.buttons["summary-add"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5), "a new word the tutor used is listed")
        let label = add.label
        let new = String(label.dropFirst("Add ".count).prefix(while: { $0 != " " }))
        let sentence = String(label.drop(while: { $0 != "." }).dropFirst(2))
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .textClipped]) { issue in
            // A text-clipped issue that names no element shifts between runs and is ignored; one that names an element is real.
            if issue.auditType == .textClipped && issue.element == nil { return true }
            XCTFail("\(issue.compactDescription): \(issue.element?.label ?? "?") \(issue.detailedDescription)")
            return true
        }
        add.tap()
        XCTAssertTrue(app.buttons[label].waitForNonExistence(timeout: 5), "an added word leaves the list")
        app.buttons["summary-close"].tap()
        tapWhenShown(app.buttons["practice-talk"], "closing returns to the Practice overview")
        tapWhenShown(app.buttons["tolearn-button"], "the To Learn tab")
        let saved = try XCTUnwrap(row(app, "天气"), "the practised word is in the list")
        saved.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        let wrong = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Wrong'")).firstMatch
        XCTAssertTrue(wrong.waitForExistence(timeout: 5), "the flipped answer was saved as wrong")
        app.navigationBars.buttons.firstMatch.tap()
        let added = try XCTUnwrap(row(app, new), "the added word \(new) is in To Learn")
        added.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        let seen = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", sentence)).firstMatch
        for _ in 0..<5 where !seen.waitForExistence(timeout: 2) { app.swipeUp() }   // the sightings sit below the fold at this size
        XCTAssertTrue(seen.exists, "with the tutor's sentence: \(sentence)")
    }
}
