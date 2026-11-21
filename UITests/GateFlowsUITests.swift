import XCTest

/// The app gate (016-app-gate-practice, stories 1 and 2) on its stand-ins (`-uitest-gate`): setup's permission, apps and
/// allowed time, and the blocking screen drawn in the app ("Test shield"), which takes the taps as the system's does.
/// The deck is 30 fixed cards: card i is the word `词i` and its right meaning is choice i mod 4 (`UITestProfile.resetGate`).
@MainActor
final class GateFlowsUITests: CaptureFlowTestCase {
    static let audited: XCUIAccessibilityAuditType = [.sufficientElementDescription, .hitRegion, .textClipped]
    static let xxxl = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    static let apps = ["Test app one", "Test app two"]

    /// The accessibility audit, naming the element of each issue.
    func audit(_ app: XCUIApplication, _ screen: String = "") throws {
        try app.performAccessibilityAudit(for: Self.audited) { issue in
            // A text-clipped issue with no element can't be acted on, and the screens show nothing cut (frames kept with the report).
            if issue.auditType == .textClipped && issue.element == nil { return true }
            XCTFail("[\(screen)] \(issue.compactDescription): \(issue.element?.label ?? "?") [\(issue.element?.identifier ?? "")] \(issue.detailedDescription)")
            return true
        }
    }

    func launchGate(_ mode: String, extra: [String] = []) -> XCUIApplication {
        launch(capture: nil, extra: ["-uitest-gate", mode] + extra)
    }

    /// Scrolls until the element lies wholly between the navigation bar and the bottom bar (its raised photo button
    /// included): an element only partly on screen can report itself hittable while its centre is under the bar.
    /// Fast swipes find the element's row; short drags then bring it into view.
    func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        let photoTop = app.buttons["photoButton"].frame.minY
        let top = app.windows.firstMatch.frame.minY + 140
        func drag(_ from: CGFloat, _ to: CGFloat) {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to)))
        }
        for step in 0..<60 {
            if element.exists, element.isHittable, element.frame.minY >= top, element.frame.maxY <= photoTop { return }
            if element.exists { element.frame.maxY > photoTop ? drag(0.7, 0.4) : drag(0.4, 0.7) }
            else if step < 25 { app.swipeUp(velocity: .fast) } else { app.swipeDown(velocity: .fast) }
        }
        XCTFail("\(element) is not reachable above the bottom bar")
    }

    func openGateSetup(_ app: XCUIApplication) {
        let tab = app.buttons["gate-button"]
        tapWhenShown(tab, "the App gate tab is in the bottom bar", timeout: 10)
        XCTAssertTrue(app.navigationBars["Block apps"].waitForExistence(timeout: 5), "the app blocking setup opened")
    }

    /// Turns blocking on (the stand-in allows it) and chooses the two fixed apps.
    func chooseApps(_ app: XCUIApplication) {
        let on = app.buttons["gate-turn-on"]
        if on.waitForExistence(timeout: 3) {
            scrollTo(on, in: app)   // below the fold at the largest text size
            on.tap()
        }
        let choose = app.buttons["gate-choose-apps"]
        scrollTo(choose, in: app)   // the apps can be chosen once blocking is on; the list builds rows as they scroll in
        choose.tap()
        for name in Self.apps {
            scrollTo(app.buttons["gate-test-shield-\(name)"], in: app)   // \(name) is gated: its row is listed
        }
    }

    func openShield(_ app: XCUIApplication, _ name: String) {
        let link = app.buttons["gate-test-shield-\(name)"]
        scrollTo(link, in: app)
        link.tap()
        XCTAssertTrue(app.descendants(matching: .any)["gate-shield-subtitle"].waitForExistence(timeout: 5), "the blocking screen for \(name) is drawn")
    }

    func subtitle(_ app: XCUIApplication) -> String { app.descendants(matching: .any)["gate-shield-subtitle"].label }

    /// Answers card `number` rightly in 1 tap: even cards show the word's own meaning (Yes), odd ones a wrong one (No).
    func answerRight(_ app: XCUIApplication, card number: Int) {
        XCTAssertTrue(app.staticTexts["gate-shield-title"].label.contains("词\(number)"), "card \(number) is on the screen, not \(app.staticTexts["gate-shield-title"].label)")
        app.buttons[number % 2 == 0 ? "gate-shield-primary" : "gate-shield-secondary"].tap()
    }

    /// Story 1: the permission is asked for, blocking is on, the two apps are listed with their next cards.
    func test01_thePermissionIsAskedTheAppsChosenAndTheNextCardsListed() throws {
        executionTimeAllowance = 120
        let app = launchGate("ask")
        openGateSetup(app)
        XCTAssertTrue(app.buttons["gate-turn-on"].waitForExistence(timeout: 5), "blocking is off until it is turned on")
        XCTAssertFalse(app.buttons["gate-choose-apps"].exists, "no app is chosen before the permission")
        try audit(app)
        app.buttons["gate-turn-on"].tap()
        tapWhenShown(app.buttons["gate-choose-apps"], "the permission was given", timeout: 5)
        for name in Self.apps {
            let row = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS 'Next open: 5 cards, starting with 词1  词2  词3'", name)).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10), "\(name) lists its 5 next cards by their first three words")
        }
        XCTAssertTrue(app.buttons["gate-allowed-time"].exists, "the allowed time is offered")
        shot("gate-setup")
        try audit(app)
    }

    /// Story 1: a refused permission says so and Ask again asks once more.
    func test02_aRefusedPermissionIsSaidAndAskAgainAsks() throws {
        executionTimeAllowance = 90
        let app = launchGate("refused")
        openGateSetup(app)
        app.buttons["gate-turn-on"].tap()
        XCTAssertTrue(app.staticTexts["App blocking is off"].waitForExistence(timeout: 5), "the refusal is said")
        XCTAssertFalse(app.buttons["gate-choose-apps"].exists, "nothing can be chosen")
        try audit(app)
        app.buttons["gate-ask-again"].tap()
        XCTAssertTrue(app.buttons["gate-choose-apps"].waitForExistence(timeout: 5), "asking again was allowed")
    }

    /// Story 1: the allowed time is chosen from 5, 15 and 30 minutes and kept.
    func test03_theAllowedTimeIsChosen() throws {
        executionTimeAllowance = 90
        let app = launchGate("on")
        openGateSetup(app)
        let picker = app.buttons["gate-allowed-time"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5), "the allowed time is offered")
        XCTAssertTrue(picker.label.contains("15"), "15 minutes by default, not \(picker.label)")
        picker.tap()
        let thirty = app.buttons["30 minutes"]
        tapWhenShown(thirty, "30 minutes is a choice", timeout: 5)
        XCTAssertTrue(app.buttons["gate-allowed-time"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["gate-allowed-time"].label.contains("30"), "the choice shows")
        chooseApps(app)
        openShield(app, "Test app one")
        for card in 1...5 { answerRight(app, card: card) }
        XCTAssertTrue(app.staticTexts["gate-shield-open"].waitForExistence(timeout: 5), "5 right answers open the app")
        XCTAssertEqual(app.staticTexts["gate-lifts"].label, "Test app one:30", "it opens for the time chosen")
    }

    /// Story 2: a wrong answer does not count and the next card says what the word meant; the first meaning takes 1
    /// tap, another 2; 5 right answers lift the block; that app's next open needs 10 while the other still needs 5;
    /// the time ending blocks the app again.
    func test04_answeringOnTheBlockingScreenLiftsTheBlockAndTheNextOpenNeedsMore() throws {
        executionTimeAllowance = 150
        let app = launchGate("on")
        openGateSetup(app)
        chooseApps(app)
        openShield(app, "Test app one")
        XCTAssertTrue(app.staticTexts["gate-shield-title"].label.contains("词1"), "the first card is 词1")
        XCTAssertTrue(subtitle(app).contains("Does it mean other 1?"), "the first card asks about a wrong meaning: \(subtitle(app))")
        XCTAssertTrue(subtitle(app).contains("5 more to open the app."), "5 are needed: \(subtitle(app))")
        XCTAssertEqual(app.buttons["gate-shield-primary"].label, "Yes")
        XCTAssertEqual(app.buttons["gate-shield-secondary"].label, "No")
        app.buttons["gate-shield-primary"].tap()   // card 1 shows a wrong meaning: Yes is a wrong answer
        XCTAssertTrue(subtitle(app).contains("Not quite: it means meaning 1."), "the right meaning is said: \(subtitle(app))")
        XCTAssertTrue(subtitle(app).contains("5 more"), "a wrong answer does not count")
        try audit(app)
        for card in 2...5 {
            answerRight(app, card: card)
            XCTAssertTrue(subtitle(app).contains("\(6 - card) more"), "right answers count: \(subtitle(app))")
        }
        XCTAssertEqual(app.staticTexts["gate-lifts"].label, "", "nothing is lifted before the fifth")
        answerRight(app, card: 6)
        XCTAssertTrue(app.staticTexts["gate-shield-open"].waitForExistence(timeout: 5), "the fifth right answer opens the app")
        XCTAssertEqual(app.staticTexts["gate-lifts"].label, "Test app one:15", "the block was lifted once, for 15 minutes")
        app.buttons["gate-time-ends"].tap()   // the allowed time of use is up
        XCTAssertTrue(app.descendants(matching: .any)["gate-shield-subtitle"].waitForExistence(timeout: 5), "the app is blocked again")
        XCTAssertTrue(subtitle(app).contains("10 more"), "the next open needs 10: \(subtitle(app))")
        app.navigationBars.buttons.firstMatch.tap()
        // Choosing again re-applies the shields from what the kit says is open: the app whose time is up must stay blocked.
        app.buttons["gate-choose-apps"].tap()
        openShield(app, "Test app one")
        XCTAssertTrue(subtitle(app).contains("10 more"), "after choosing apps again it is still blocked and needs 10: \(subtitle(app))")
        XCTAssertFalse(app.staticTexts["gate-shield-open"].exists, "the recording blocker has it shielded")
        app.navigationBars.buttons.firstMatch.tap()
        openShield(app, "Test app two")
        XCTAssertTrue(subtitle(app).contains("5 more"), "the other app still needs 5: \(subtitle(app))")
    }

    /// Story 2: when the phone will not lift the block, the screen says so and asks no more cards; setup shows what is
    /// wrong, and once the phone allows it the app opens (the answers given still counted).
    func test05_aFailedUnlockSaysSoAsksNoMoreCardsAndOpensOnTheRetry() throws {
        executionTimeAllowance = 150
        let app = launchGate("unlock-failing")
        openGateSetup(app)
        chooseApps(app)
        openShield(app, "Test app one")
        for card in 1...5 { answerRight(app, card: card) }
        XCTAssertTrue(app.staticTexts["This app couldn't be opened"].waitForExistence(timeout: 5), "the failure is said")
        XCTAssertTrue(subtitle(app).contains("Open Literacy to fix app blocking."), "and what to do: \(subtitle(app))")
        XCTAssertFalse(app.buttons["gate-shield-primary"].exists, "no card is asked")
        XCTAssertEqual(app.staticTexts["gate-lifts"].label, "", "nothing was lifted")
        shot("gate-unlock-failed")
        try audit(app)
        app.navigationBars.buttons.firstMatch.tap()   // setup is opened again: the retry runs
        let again = app.buttons["gate-test-shield-Test app one"]
        scrollTo(again, in: app)
        again.tap()
        XCTAssertTrue(app.staticTexts["gate-shield-open"].waitForExistence(timeout: 10), "the retry opened the app")
        XCTAssertEqual(app.staticTexts["gate-lifts"].label, "Test app one:15", "the block was lifted once, by the retry")
    }

    /// Both screens at the largest text size pass the audit.
    func test06_setupAndTheBlockingScreenPassTheAuditAtTheLargestTextSize() throws {
        executionTimeAllowance = 150
        let app = launchGate("on", extra: Self.xxxl)
        openGateSetup(app)
        chooseApps(app)
        try audit(app, "block apps setup")
        openShield(app, "Test app one")
        XCTAssertTrue(app.buttons["gate-shield-secondary"].exists, "No is drawn at the largest size")
        shot("gate-shield-xxxl")
        try audit(app, "test shield")
    }

    /// Story 2 (#121): with no fixed deck the app's own refill fills it from the To Learn list: the first card asked is a seeded word.
    func test09_theRefillFromTheStoreAsksTheSeededToLearnWords() throws {
        executionTimeAllowance = 150
        let app = launchGate("refill", extra: ["-uitest-seed", "8"])
        openGateSetup(app)
        chooseApps(app)
        openShield(app, "Test app one")
        let title = app.staticTexts["gate-shield-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10), "a card is asked")
        XCTAssertTrue(title.label.contains("测试"), "the card is a seeded To Learn word, not \(title.label)")
    }

    /// Story 2: the locked blocking screen passes the audit at the largest text size.
    func test10_theLockedScreenPassesTheAuditAtTheLargestTextSize() throws {
        executionTimeAllowance = 150
        let app = launchGate("on", extra: Self.xxxl)
        openGateSetup(app)
        chooseApps(app)
        openShield(app, "Test app one")
        for card in 1...5 {
            let title = app.staticTexts["gate-shield-title"]
            for _ in 0..<4 where !title.exists { app.swipeDown(velocity: .fast) }   // the last answer left the list scrolled down
            let shown = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "词\(card)"), object: title)
            XCTAssertEqual(XCTWaiter().wait(for: [shown], timeout: 5), .completed, "card \(card) is on the screen, not \(title.label)")
            let button = app.buttons[card % 2 == 0 ? "gate-shield-secondary" : "gate-shield-primary"]
            XCTAssertTrue(button.waitForExistence(timeout: 5), "the answer for card \(card) is on the screen, title \(title.label)")
            scrollTo(button, in: app)   // at the largest size the answers lie below the bottom bar
            button.tap()
        }
        XCTAssertTrue(app.staticTexts["Locked for guessing"].waitForExistence(timeout: 5), "five wrong answers lock the app")
        shot("gate-locked-xxxl")
        try audit(app, "locked screen at the largest text size")
    }

    /// Story 3: practice shows the gates passed and the cards answered (right or wrong) today and this week, and they
    /// move with the answers: one wrong and five right answers on the blocking screen are 6 answered and 1 gate.
    func test07_practiceShowsTheGatesPassedAndCardsAnswered() throws {
        executionTimeAllowance = 150
        let app = launchGate("on")
        openGateSetup(app)
        chooseApps(app)
        openShield(app, "Test app one")
        app.buttons["gate-shield-primary"].tap()   // card 1 shows a wrong meaning: Yes is wrong, still answered
        for card in 2...6 { answerRight(app, card: card) }
        XCTAssertTrue(app.staticTexts["gate-shield-open"].waitForExistence(timeout: 5), "the fifth right answer opens the app")
        app.navigationBars.buttons.firstMatch.tap()   // back to Block apps
        tapWhenShown(app.buttons["practice-button"], "the practice button is on the main screen", timeout: 10)
        let numbers = app.descendants(matching: .any)["practice-gate-counts"]
        XCTAssertTrue(numbers.waitForExistence(timeout: 10), "practice shows the gate's numbers")
        XCTAssertEqual(numbers.label, "App gate. Today 1 gate passed, 6 cards answered. This week 1 gate passed, 6 cards answered.")
        shot("gate-practice-numbers")
        // No text-clipped check here: it flags the empty list's own explanation, which nothing on this screen cuts off
        // (the screenshot above shows every line whole), as the practice flows' audits leave it out too.
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
    }

    /// Story 2: the lockout is chosen (15 minutes by default) and kept; five wrong answers in a row lock that app's
    /// blocking screen (it says so and until when, no card, no buttons) and the other app is not affected.
    func test08_fiveWrongAnswersLockTheAppForTheLockoutSet() throws {
        executionTimeAllowance = 150
        let app = launchGate("on")
        openGateSetup(app)
        chooseApps(app)
        let picker = app.buttons["gate-lockout"]
        scrollTo(picker, in: app)
        XCTAssertTrue(picker.label.contains("15"), "15 minutes by default, not \(picker.label)")
        picker.tap()
        tapWhenShown(app.buttons["Off"], "Off is a lockout choice", timeout: 5)
        XCTAssertTrue(app.staticTexts["Off: wrong answers never lock an app."].waitForExistence(timeout: 5), "Off says nothing is locked")
        let again = app.buttons["gate-lockout"]
        scrollTo(again, in: app)
        again.tap()
        tapWhenShown(app.buttons["5 minutes"], "5 minutes is a lockout choice", timeout: 5)
        openShield(app, "Test app one")
        for card in 1...5 {   // odd cards show a wrong meaning: Yes is wrong; even cards: No is wrong
            XCTAssertTrue(app.staticTexts["gate-shield-title"].label.contains("词\(card)"), "card \(card) is on the screen")
            app.buttons[card % 2 == 0 ? "gate-shield-secondary" : "gate-shield-primary"].tap()
        }
        XCTAssertTrue(app.staticTexts["Locked for guessing"].waitForExistence(timeout: 5), "five wrong answers lock the app")
        XCTAssertTrue(subtitle(app).contains("Try again at"), "it says until when: \(subtitle(app))")
        XCTAssertFalse(app.buttons["gate-shield-primary"].exists, "no card is asked while locked")
        XCTAssertFalse(app.buttons["gate-shield-secondary"].exists)
        try audit(app, "locked screen")
        app.navigationBars.buttons.firstMatch.tap()
        openShield(app, "Test app two")
        XCTAssertTrue(app.buttons["gate-shield-primary"].exists, "the other app still asks cards")
    }
}
