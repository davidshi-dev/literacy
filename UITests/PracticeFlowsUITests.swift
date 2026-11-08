import XCTest

/// Practice (011-word-practice) on the seeded list: every word has the reading "cè shì" and the meaning
/// "test meaning N". Each test launches the app once.
@MainActor
final class PracticeFlowsUITests: CaptureFlowTestCase {
    func openPractice(_ app: XCUIApplication) {
        let button = app.buttons["practice-button"]
        XCTAssertTrue(button.waitForExistence(timeout: 15), "the practice button is on the main screen")
        button.tap()
    }

    func start(_ app: XCUIApplication) {
        let start = app.buttons["practice-start"]
        XCTAssertTrue(start.waitForExistence(timeout: 10), "practice offers to start")
        start.tap()
    }

    /// Story 1 and Story 2: one tap opens practice, one more shows the first card; a read card takes a reveal and a grade.
    func test01_theFirstCardIsTwoTapsAwayAndAReadCardTakesTwo() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-seed", "12", "-uitest-reseed", "YES"])
        openPractice(app)
        XCTAssertTrue(app.otherElements["practice-counts"].waitForExistence(timeout: 10)
                      || app.staticTexts["due now"].waitForExistence(timeout: 2), "the counts are shown")
        start(app)
        let reveal = app.buttons["practice-reveal"]
        XCTAssertTrue(reveal.waitForExistence(timeout: 5), "the first card is a read card")
        reveal.tap()
        XCTAssertTrue(app.buttons["practice-knew"].waitForExistence(timeout: 5), "revealing shows the grades")
        app.buttons["practice-knew"].tap()
        XCTAssertTrue(app.textFields["practice-reading-field"].waitForExistence(timeout: 5),
                      "the next card is a write-the-reading card")
    }

    /// Stories 3, 4 and 5: write the reading, choose a meaning, then "I know this" and undo.
    func test02_writeChooseAndKnowThisWithUndo() throws {
        executionTimeAllowance = 150
        let app = launch(capture: nil, extra: ["-uitest-seed", "12", "-uitest-reseed", "YES"])
        openPractice(app)
        start(app)
        app.buttons["practice-reveal"].tap()
        app.buttons["practice-knew"].tap()

        let field = app.textFields["practice-reading-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("ce4 shi4")
        app.buttons["practice-check"].tap()
        // A right answer moves on by itself; a wrong one would wait on Continue.

        let meaning = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'test meaning'")).firstMatch
        XCTAssertTrue(meaning.waitForExistence(timeout: 5), "a choose-meaning card follows")
        XCTAssertFalse(app.buttons["practice-continue"].exists, "a reading typed with tone digits was right")
        XCTAssertFalse(app.staticTexts["practice-right-reading"].exists, "no reading before the tap")
        // A wrong tap waits on Continue (a right one moves on after 700 ms), so the reading can be read.
        let word = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '测试'")).firstMatch
        XCTAssertTrue(word.exists, "the card shows its word")
        let right = "test meaning " + word.label.dropFirst(2)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'test meaning ' AND label != %@", right)).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["practice-right-reading"].waitForExistence(timeout: 3), "the tap shows the word's reading")
        let result = app.staticTexts["practice-result"]
        XCTAssertTrue(result.waitForExistence(timeout: 3) || app.buttons["practice-reveal"].waitForExistence(timeout: 3),
                      "a tap says at once whether it was right")
        if app.buttons["practice-continue"].exists { app.buttons["practice-continue"].tap() }

        // The next card is a read card again; mark its word known, then bring it back.
        XCTAssertTrue(app.buttons["practice-reveal"].waitForExistence(timeout: 5))
        let know = app.buttons["practice-know"]
        XCTAssertTrue(know.exists, "every card offers I know this")
        know.tap()
        let undo = app.buttons["practice-undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "undo is offered right after")
        undo.tap()
        XCTAssertTrue(app.buttons["practice-reveal"].waitForExistence(timeout: 5), "the word is asked again")
        XCTAssertFalse(undo.exists, "undo is spent")
    }

    /// Story 1, 8: wrong answers show the right reading, "Don't know" counts wrong, and leaving ends the session with no confirmation.
    func test03_dontKnowThenLeave() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-seed", "12", "-uitest-reseed", "YES"])
        openPractice(app)
        start(app)
        app.buttons["practice-reveal"].tap()
        app.buttons["practice-forgot"].tap()
        XCTAssertTrue(app.buttons["practice-dont-know"].waitForExistence(timeout: 5))
        app.buttons["practice-dont-know"].tap()
        XCTAssertTrue(app.staticTexts["Not quite"].waitForExistence(timeout: 5), "Don't know is a wrong answer")
        XCTAssertTrue(app.buttons["practice-continue"].exists, "a wrong answer waits to be read")
        app.buttons["practice-leave"].tap()
        XCTAssertTrue(app.buttons["practice-button"].waitForExistence(timeout: 10), "leaving returns to the list at once")
        // The word shows its answers in its detail.
        openPractice(app)
        let due = app.staticTexts["due now"]
        XCTAssertTrue(due.waitForExistence(timeout: 10), "practice shows its counts again")
    }

    /// Story 6: the card kinds can be turned off, and the last one cannot.
    func test04_theLastCardKindStaysOn() throws {
        executionTimeAllowance = 90
        let app = launch(capture: nil, extra: ["-uitest-seed", "3", "-uitest-reseed", "YES"])
        openPractice(app)
        app.buttons["Settings"].tap()
        let read = app.switches["Read the word where you met it"]
        let others = ["Write the word's reading", "Choose the word's meaning", "Write a sentence with the word",
                      "Write a sentence in the reading aid", "Translate a sentence", "Fill the gap in a sentence"]
            .map { app.switches[$0] }
        XCTAssertTrue(read.waitForExistence(timeout: 5))
        for toggle in others {
            flip(toggle)
            XCTAssertEqual(toggle.value as? String, "0", "\(toggle.label) is off")
        }
        scrollTo(read)
        XCTAssertEqual(read.value as? String, "1", "Read is still on")
        XCTAssertFalse(read.isEnabled, "the last kind can't be turned off")
        XCTAssertTrue(app.staticTexts["At least one kind of card stays on."].exists, "and says why")
        // Put them back for the next launch (the choices live in the shared defaults).
        others.forEach(flip)
    }

    /// Story 10: the four sentence kinds are listed, on by default, and each can be turned off.
    func test04b_theFourSentenceKindsAreListedAndOnByDefault() throws {
        executionTimeAllowance = 90
        let app = launch(capture: nil, extra: ["-uitest-seed", "3", "-uitest-reseed", "YES"])
        openPractice(app)
        app.buttons["Settings"].tap()
        let titles = ["Write a sentence with the word", "Write a sentence in the reading aid", "Translate a sentence",
                      "Fill the gap in a sentence"]
        XCTAssertTrue(app.switches[titles[0]].waitForExistence(timeout: 5), "the sentence kinds are in the list")
        for title in titles {
            XCTAssertEqual(app.switches[title].value as? String, "1", "\(title) is on by default")
        }
        flip(app.switches[titles[3]])
        XCTAssertEqual(app.switches[titles[3]].value as? String, "0", "a kind can be turned off")
        flip(app.switches[titles[3]])
        XCTAssertEqual(app.switches[titles[3]].value as? String, "1", "and on again")
    }

    /// Scrolls the settings form until `element` can be tapped (down first, then back up); at most four swipes.
    private func scrollTo(_ element: XCUIElement) {
        let app = XCUIApplication()
        for up in [true, true, false, false, false] where !element.isHittable {
            if up { app.swipeUp() } else { app.swipeDown() }
        }
    }

    /// A form switch is turned by its control at the row's trailing edge; the middle of the row is its label.
    private func flip(_ toggle: XCUIElement) {
        scrollTo(toggle)
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
    }

    /// Looks: practice at the largest text size.
    func test05_accessibilityAtTheLargestTextSize() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-seed", "3", "-uitest-reseed", "YES", "-UIPreferredContentSizeCategoryName",
                                               "UICTContentSizeCategoryAccessibilityXXXL"])
        openPractice(app)
        XCTAssertTrue(app.buttons["practice-start"].waitForExistence(timeout: 10))
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
        start(app)
        XCTAssertTrue(app.buttons["practice-reveal"].waitForExistence(timeout: 5))
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
    }

    // MARK: What the owner reads on each card

    /// Story 2: a read card shows one sentence (not the sighting), its translation and the word's reading only after the
    /// reveal (the translator stand-in answers `EN: <sentence>`), and the revealed word opens its detail.
    func test06_theReadingAndTranslationWaitForTheRevealAndTheWordOpensItsDetail() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-seed-sentence", "YES", "-uitest-translator", "installed"])
        openPractice(app)
        start(app)
        XCTAssertTrue(app.buttons["practice-reveal"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["practice-sentence"].label, "今天天气很好。", "one sentence, not the whole sighting")
        XCTAssertFalse(app.staticTexts["practice-reading"].exists, "no reading before the answer is revealed")
        XCTAssertFalse(app.staticTexts["practice-translation"].exists, "no translation before the answer is revealed")
        app.buttons["practice-reveal"].tap()
        XCTAssertTrue(app.staticTexts["practice-reading"].waitForExistence(timeout: 5), "revealing shows the word's reading")
        XCTAssertTrue(app.staticTexts["practice-translation"].waitForExistence(timeout: 5), "the sentence's translation shows")
        XCTAssertEqual(app.staticTexts["practice-translation"].label, "EN: 今天天气很好。", "revealing shows the sentence's translation")
        app.buttons["practice-word"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Seen '")).firstMatch
            .waitForExistence(timeout: 5), "the revealed word opens its To Learn detail")
        XCTAssertTrue(app.staticTexts["detail-level"].waitForExistence(timeout: 5),
                      "the detail opened from practice shows the word's level beside its reading")
    }

    /// Story 3: a wrong reading shows the right one and the word's definitions.
    func test07_aWrongReadingShowsTheRightOneAndTheMeaning() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-seed", "3", "-uitest-reseed", "YES"])
        openPractice(app)
        start(app)
        app.buttons["practice-reveal"].tap()
        app.buttons["practice-knew"].tap()
        let field = app.textFields["practice-reading-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("ce shu")
        app.buttons["practice-check"].tap()
        XCTAssertTrue(app.staticTexts["Not quite"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["practice-right-reading"].label, "cè shì", "the right reading is shown")
        XCTAssertTrue(app.staticTexts["practice-definitions"].label.hasPrefix("test meaning"),
                      "with the word's definitions")
    }

    /// Story 6: first-run setup has the practice choices.
    func test08_firstRunSetupHasThePracticeStep() throws {
        executionTimeAllowance = 90
        let app = launch(capture: nil, extra: ["-uitest-fresh-setup"])
        for label in ["Cards per session", "New words per day"] {
            let choice = app.staticTexts[label]
            var scrolls = 0
            while !choice.exists, scrolls < 10 {
                app.swipeUp()
                scrolls += 1
            }
            XCTAssertTrue(choice.exists, "setup lists \(label)")
        }
    }

    /// Story 8: a finished session shows its summary, and the word's detail then shows when it is next due and the answer.
    func test09_theSummaryAndTheWordsDetailShowTheSession() throws {
        executionTimeAllowance = 150
        let app = launch(capture: nil, extra: ["-uitest-seed", "3", "-uitest-reseed", "YES"])
        openPractice(app)
        start(app)
        app.buttons["practice-reveal"].tap()
        XCTAssertTrue(app.buttons["practice-word"].waitForExistence(timeout: 5))
        let word = app.buttons["practice-word"].label
        app.buttons["practice-knew"].tap()
        // The rest are marked known until the session ends (three words, so at most two more cards).
        for _ in 0..<4 where !app.buttons["practice-done"].exists {
            let know = app.buttons["practice-know"]
            if know.waitForExistence(timeout: 3) { know.tap() }
        }
        XCTAssertTrue(app.otherElements["practice-summary"].waitForExistence(timeout: 5)
                      || app.buttons["practice-done"].waitForExistence(timeout: 5), "the summary is shown")
        XCTAssertTrue(app.staticTexts["Cards answered"].exists)
        XCTAssertTrue(app.staticTexts["Familiarity changed"].exists, "the words set to known are listed")
        app.buttons["practice-done"].tap()
        let row = try XCTUnwrap(row(app, word), "the practised word is in the list")
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts["Next due"].waitForExistence(timeout: 5), "the detail shows when the word is next due")
        XCTAssertTrue(app.staticTexts["Read the word where you met it"].exists, "and the answer given")
    }

    /// 010 stories 2 and 3: the card's speaker asks for the word, and leaving practice stops it.
    func test10_leavingPracticeWhileTheWordSpeaksStopsIt() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-seed", "3", "-uitest-reseed", "YES", "-uitest-probes"])
        openPractice(app)
        start(app)
        app.buttons["practice-reveal"].tap()
        let speak = app.buttons["Speak"].firstMatch
        XCTAssertTrue(speak.waitForExistence(timeout: 5), "the revealed card has a speaker")
        speak.tap()
        let asked = speechRequests(app, waitingFor: 1)
        XCTAssertEqual(asked.count, 1)
        XCTAssertTrue(asked.first?.hasPrefix("zh-CN:测试") == true, "the card's word is asked for in its voice: \(asked)")
        XCTAssertTrue(speechActive(app, is: true), "it is speaking")
        app.buttons["practice-leave"].tap()
        XCTAssertTrue(app.buttons["practice-button"].waitForExistence(timeout: 10), "practice is left")
        XCTAssertTrue(speechActive(app, is: false, timeout: 3), "leaving practice stopped the speech")
    }

    /// 010 story 3: with no voice installed the card's speaker is off and the card says why.
    func test11_withNoVoiceTheCardSaysWhyItsSpeakerIsOff() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, voice: "absent", extra: ["-uitest-seed", "3", "-uitest-reseed", "YES"])
        openPractice(app)
        start(app)
        app.buttons["practice-reveal"].tap()
        let speak = app.buttons["Speak"].firstMatch
        XCTAssertTrue(speak.waitForExistence(timeout: 5), "the revealed card has a speaker")
        XCTAssertFalse(speak.isEnabled, "it is disabled")
        // The list under practice has the same notice: the card's own is the one on screen, beside the speaker.
        let notice = app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'voice is installed'")).firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 3) && notice.isHittable, "and the card says why")
    }

    /// 010 story 3 (here because it replaces the
    /// whole list, which the capture flows share): a 100-row list looks up the voice at most once, scrolling none.
    func test12_aHundredRowListLooksUpTheVoiceAtMostOnce() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-probes", "-uitest-seed", "100", "-uitest-reseed", "YES"])
        XCTAssertTrue(waitForCount(app, 100), "the seeded list is showing")
        XCTAssertTrue(app.buttons["Speak"].firstMatch.waitForExistence(timeout: 10), "its rows are drawn")
        let drawn = voiceLookups(app)
        XCTAssertLessThanOrEqual(drawn, 1, "at most one voice lookup after the list draws")
        for _ in 0..<4 { app.swipeUp() }
        XCTAssertEqual(voiceLookups(app), drawn, "scrolling made none")
        let speak = app.buttons["Speak"].firstMatch
        XCTAssertTrue(speak.waitForExistence(timeout: 5))
        speak.tap()
        XCTAssertEqual(speechRequests(app, waitingFor: 1).count, 1, "a control still speaks")
    }

    // MARK: Story 9: the hint

    /// A session on 天气 (one sighting, so the bank's sentences are the other examples) asking only `kinds`.
    private func practiceWord(_ kinds: String, extra: [String] = ["-uitest-seed-sentence", "YES"]) -> XCUIApplication {
        let app = launch(capture: nil, extra: extra + ["-uitest-practice-kinds", kinds])
        openPractice(app)
        start(app)
        return app
    }

    /// A write card: Hint shows one highlighted sentence, with no reading or translation, once; grading is as usual.
    func test13_aWriteCardsHintShowsOneSentenceOnceAndGradingIsUnchanged() throws {
        executionTimeAllowance = 120
        let app = practiceWord("writeReading")
        let hint = app.buttons["practice-hint"]
        XCTAssertTrue(app.textFields["practice-reading-field"].waitForExistence(timeout: 10), "a write card")
        XCTAssertTrue(hint.waitForExistence(timeout: 5))
        XCTAssertTrue(hint.isEnabled, "天气 has example sentences")
        hint.tap()
        let sentence = app.staticTexts["practice-hint-sentence"]
        XCTAssertTrue(sentence.waitForExistence(timeout: 5), "the hint shows a sentence")
        XCTAssertTrue(sentence.label.contains("天气"), "that holds the word: \(sentence.label)")
        XCTAssertFalse(app.staticTexts["practice-reading"].exists || app.staticTexts["practice-translation"].exists,
                       "with no reading aid or translation")
        XCTAssertFalse(hint.isEnabled, "a write card's hint is given once")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
        app.textFields["practice-reading-field"].tap()
        app.textFields["practice-reading-field"].typeText("tian1 qi4")
        app.buttons["practice-check"].tap()
        XCTAssertTrue(app.staticTexts["Right"].waitForExistence(timeout: 5), "a hinted right answer is right")
    }

    /// A choose card: Hint shows the sentence once and the answer is graded as usual.
    func test14_aChooseCardsHintShowsOneSentenceOnceAndGradingIsUnchanged() throws {
        executionTimeAllowance = 120
        let app = practiceWord("chooseMeaning")
        let hint = app.buttons["practice-hint"]
        XCTAssertTrue(hint.waitForExistence(timeout: 10))
        XCTAssertTrue(hint.isEnabled)
        hint.tap()
        XCTAssertTrue(app.staticTexts["practice-hint-sentence"].waitForExistence(timeout: 5), "the hint shows a sentence")
        XCTAssertFalse(hint.isEnabled, "given once")
        app.buttons["test weather"].tap()
        XCTAssertTrue(app.staticTexts["Right"].waitForExistence(timeout: 5), "a hinted right answer is right")
    }

    /// A read card: each Hint tap swaps the sentence for a different one; the reveal shows the card's own again.
    func test15_aReadCardsHintSwapsTheSentenceEachTap() throws {
        executionTimeAllowance = 120
        let app = practiceWord("read")
        let sentence = app.staticTexts["practice-sentence"]
        XCTAssertTrue(sentence.waitForExistence(timeout: 10))
        let own = sentence.label
        let hint = app.buttons["practice-hint"]
        XCTAssertTrue(hint.isEnabled)
        hint.tap()
        XCTAssertTrue(labelChanges(sentence, from: own), "the first tap replaces the sentence")
        let first = sentence.label
        XCTAssertNotEqual(first, own)
        XCTAssertTrue(first.contains("天气"))
        XCTAssertTrue(hint.isEnabled, "a read card's hint can be taken again")
        hint.tap()
        XCTAssertTrue(labelChanges(sentence, from: first), "the next tap gives a different sentence")
        let second = sentence.label
        XCTAssertNotEqual(second, first, "the next tap gives a different sentence")
        app.buttons["practice-reveal"].tap()
        XCTAssertTrue(app.staticTexts["practice-translation"].waitForExistence(timeout: 5))
        XCTAssertEqual(sentence.label, own, "the reveal shows the card's own sentence with its translation")
        XCTAssertFalse(hint.exists, "no hint after the reveal")
    }

    /// 001 Story 12: a read card's own sentence is deleted after a confirmation (cancelling keeps it); the card then
    /// shows the library's sentence, which has no delete, and the card is graded as usual.
    func test17_aReadCardsSentenceIsDeletedAndTheNextOneShowsWithNoDelete() throws {
        executionTimeAllowance = 120
        let app = practiceWord("read")
        let sentence = app.staticTexts["practice-sentence"]
        XCTAssertTrue(sentence.waitForExistence(timeout: 10))
        let own = sentence.label
        let delete = app.buttons["practice-delete-sentence"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "the owner's own sentence has a delete")
        delete.tap()
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 5), "it asks first")
        app.buttons["Cancel"].tap()
        XCTAssertEqual(sentence.label, own, "cancelling keeps it")
        delete.tap()
        XCTAssertTrue(app.buttons["Delete"].waitForExistence(timeout: 5))
        app.buttons["Delete"].tap()
        XCTAssertTrue(labelChanges(sentence, from: own), "the library's sentence replaces it")
        XCTAssertTrue(sentence.label.contains("天气"))
        XCTAssertFalse(delete.waitForExistence(timeout: 2), "a library sentence has no delete")
        app.buttons["practice-reveal"].tap()
        XCTAssertTrue(app.buttons["practice-knew"].waitForExistence(timeout: 5), "the card is graded as usual")
        app.buttons["practice-knew"].tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.buttons["practice-knew"])
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 5), .completed, "and the session moves on")
    }

    /// 008 Story 2: a read card's own sentence is reported with the card's word picked; Not text on it swaps the card to
    /// the library's sentence, which has no Report.
    func test18_aReadCardsSentenceIsReportedWithItsWordPickedAndTheLibrarysHasNoReport() throws {
        executionTimeAllowance = 120
        let app = practiceWord("read", extra: ["-uitest-seed-sentence", "PAIR"])
        let sentence = app.staticTexts["practice-sentence"]
        XCTAssertTrue(sentence.waitForExistence(timeout: 10))
        let own = sentence.label
        let report = app.buttons["practice-report-sentence"]
        XCTAssertTrue(report.waitForExistence(timeout: 5), "the owner's own sentence has a Report")
        report.tap()
        XCTAssertTrue(app.navigationBars["Report word"].waitForExistence(timeout: 5))
        let word = app.buttons["天气"], other = app.buttons["公园"]
        XCTAssertTrue(word.waitForExistence(timeout: 5) && other.exists, "the sentence's words are chips")
        XCTAssertTrue(word.isSelected, "the card's word starts picked")
        XCTAssertFalse(other.isSelected)
        app.buttons["Save"].tap()   // Not text
        XCTAssertTrue(labelChanges(sentence, from: own), "the library's sentence replaces it")
        XCTAssertFalse(report.waitForExistence(timeout: 2), "a library sentence has no Report")
    }

    private func labelChanges(_ element: XCUIElement, from old: String) -> Bool {
        XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", old), object: element)],
                         timeout: 5) == .completed
    }

    /// A word with no example sentence: Hint is disabled and says why.
    func test16_withNoExampleSentenceTheHintIsOffAndSaysWhy() throws {
        executionTimeAllowance = 90
        let app = practiceWord("writeReading", extra: ["-uitest-seed", "3", "-uitest-reseed", "YES"])
        let hint = app.buttons["practice-hint"]
        XCTAssertTrue(hint.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["practice-hint-unavailable"].waitForExistence(timeout: 5), "the card says why")
        XCTAssertFalse(hint.isEnabled, "the control is disabled")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
    }

    // MARK: Story 10: use the word in a sentence

    /// 天气 at familiarity 2 with a good, translated sentence, asked as `kind` only, the stand-in model answering as `commenter`
    /// says (`slow` after `delay` ms); the probes carry the comment's time.
    private func sentenceCard(_ kind: String, commenter: String = "available", delay: Int = 1500,
                              extra: [String] = []) -> XCUIApplication {
        practiceWord(kind, extra: ["-uitest-seed-sentence", "YES", "-uitest-seed-level", "2", "-uitest-commenter", commenter,
                                   "-uitest-comment-delay", "\(delay)", "-uitest-probes"] + extra)
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// Types `text` into the sentence field and submits it.
    private func submitSentence(_ app: XCUIApplication, _ text: String) {
        let field = element(app, "practice-sentence-field")
        XCTAssertTrue(field.waitForExistence(timeout: 10), "a sentence card has its field")
        XCTAssertFalse(app.buttons["practice-submit"].isEnabled, "Submit waits for a sentence")
        field.tap()
        field.typeText(text)
        app.buttons["practice-submit"].tap()
    }

    /// Waits up to `seconds` for the comment block's label to hold `text`.
    private func commentShows(_ app: XCUIApplication, _ text: String, within seconds: TimeInterval) -> Bool {
        let comment = element(app, "practice-comment")
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", text), object: comment)],
                                timeout: seconds) == .completed
    }

    /// A write card: no Hint; Submit shows "checking" while the model is slow, the grades are there before the comment,
    /// then the comment arrives with its time, and Knew ends the session.
    func test19_aWrittenSentenceIsGradableWhileTheCommentIsStillChecking() throws {
        executionTimeAllowance = 120
        let app = sentenceCard("writeSentence", commenter: "slow", delay: 4000)
        XCTAssertFalse(app.buttons["practice-hint"].exists, "no hint on a sentence card")
        submitSentence(app, "今天天气很好")
        XCTAssertTrue(commentShows(app, "Checking", within: 3), "the card says it is checking")
        XCTAssertTrue(app.buttons["practice-knew"].exists && app.buttons["practice-forgot"].exists,
                      "grading is offered before the comment")
        XCTAssertTrue(element(app, "practice-your-sentence").label.contains("天气"), "the card shows the sentence as written")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
        XCTAssertTrue(commentShows(app, "Looks right", within: 15), "the comment arrives into the block")
        let probe = element(app, "comment-ms")
        XCTAssertTrue(probe.waitForExistence(timeout: 5), "the comment's time is on screen")
        let ms = Int((probe.value as? String ?? "").replacingOccurrences(of: ",", with: "")) ?? -1
        XCTAssertGreaterThanOrEqual(ms, 3500, "the debug timings carry the comment's time from submitting; value \(String(describing: probe.value))")
        app.buttons["practice-knew"].tap()
        XCTAssertTrue(app.buttons["practice-done"].waitForExistence(timeout: 5), "the grade ended the session")
    }

    /// A reading-aid card says so in its prompt; grading does not wait for a comment that will not come for 20 s.
    func test20_aReadingAidCardAsksForPinyinAndGradesWithoutWaiting() throws {
        executionTimeAllowance = 90
        let app = sentenceCard("writeSentenceReading", commenter: "slow", delay: 20000)
        let field = element(app, "practice-sentence-field")
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'pinyin, tones optional'")).firstMatch.exists,
                      "the prompt names the reading aid")
        submitSentence(app, "jintian tianqi hen hao")
        XCTAssertTrue(commentShows(app, "Checking", within: 3))
        app.buttons["practice-knew"].tap()
        XCTAssertTrue(app.buttons["practice-done"].waitForExistence(timeout: 5), "the grade did not wait for the model")
    }

    /// A translate card shows the translation as its prompt and, once submitted, the original beside the sentence.
    func test21_aTranslateCardShowsTheOriginalAfterSubmitting() throws {
        executionTimeAllowance = 90
        let app = sentenceCard("translate")
        let prompt = element(app, "practice-translate-prompt")
        XCTAssertTrue(prompt.waitForExistence(timeout: 10))
        // The card takes any good sentence that has a translation: the seeded one (stored) or a bank one (stand-in "EN: ...").
        let translation = prompt.label
        XCTAssertFalse(element(app, "practice-original").exists, "the original waits for the answer")
        submitSentence(app, "今天天气很好")
        let original = element(app, "practice-original").label.replacingOccurrences(of: "Original, ", with: "")
        XCTAssertEqual(translation, original == "今天天气很好。" ? "The weather is nice today." : "EN: \(original)",
                       "the prompt is the translation of the original shown after the answer")
        XCTAssertTrue(commentShows(app, "Looks right", within: 10))
        app.buttons["practice-knew"].tap()
        XCTAssertTrue(app.buttons["practice-done"].waitForExistence(timeout: 5))
    }

    /// With no model the card says why and Knew still records, at the largest text size.
    func test22_withNoModelTheCardSaysWhyAndGradingStillWorks() throws {
        executionTimeAllowance = 90
        let app = sentenceCard("writeSentence", commenter: "unavailable-notEnabled",
                               extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        submitSentence(app, "今天天气很好")
        XCTAssertTrue(commentShows(app, "Apple Intelligence is off", within: 5), "the card names the reason")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
        app.buttons["practice-knew"].tap()
        XCTAssertTrue(app.buttons["practice-done"].waitForExistence(timeout: 5))
    }

    /// Fill the gap, typed right: the blanked sentence is shown with no Hint, "Right" at once, and the session goes on.
    func test23_fillTheGapRight() throws {
        executionTimeAllowance = 90
        let app = sentenceCard("fillGap")
        let sentence = element(app, "practice-gap-sentence")
        XCTAssertTrue(sentence.waitForExistence(timeout: 10), "the sentence is shown")
        XCTAssertFalse(sentence.label.contains("天气"), "with the word blanked out: \(sentence.label)")
        XCTAssertFalse(app.buttons["practice-hint"].exists, "no hint on a sentence card")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
        let field = element(app, "practice-gap-field")
        field.tap()
        field.typeText("天 气")
        app.buttons["practice-check"].tap()
        // A right answer moves on by itself after 0.7 s; a wrong one would wait on Continue.
        XCTAssertTrue(app.buttons["practice-done"].waitForExistence(timeout: 10), "spacing is ignored and the right answer moved on")
        XCTAssertFalse(app.buttons["practice-continue"].exists)
    }

    /// Fill the gap, typed wrong, at the largest text size: it says so, shows the word, and Continue goes on.
    func test24_fillTheGapWrongShowsTheWord() throws {
        executionTimeAllowance = 90
        let app = sentenceCard("fillGap", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let field = element(app, "practice-gap-field")
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("朋友")
        // With the gap field and its keyboard on screen; the keyboard's own cells are not ours, so only clipping is audited here.
        try app.performAccessibilityAudit(for: .textClipped)
        app.buttons["practice-check"].tap()
        XCTAssertEqual(element(app, "practice-result").label, "Not quite")
        XCTAssertEqual(element(app, "practice-right-word").label, "天气", "the right word is shown")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
        app.buttons["practice-continue"].tap()
        XCTAssertTrue(element(app, "practice-gap-field").waitForExistence(timeout: 5), "a wrong word comes again")
    }

    /// A word at familiarity 1 gets no sentence card even when only sentence kinds come first: it is asked as read.
    func test25_aLevelOneWordGetsNoSentenceCard() throws {
        executionTimeAllowance = 90
        let app = practiceWord("fillGap,writeSentence,translate,writeSentenceReading,read")
        XCTAssertTrue(app.buttons["practice-reveal"].waitForExistence(timeout: 10), "a read card")
        for id in ["practice-gap-field", "practice-sentence-field", "practice-translate-prompt"] {
            XCTAssertFalse(element(app, id).exists, id)
        }
    }

    /// Opens 天气's detail from the list, for a test that is on the list screen.
    private func openWordDetail(_ app: XCUIApplication) throws {
        let word = try XCTUnwrap(row(app, "天气"), "天气 is in the list")
        word.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
    }

    /// Flow 2's end: a sentence graded Knew is listed in the word's detail, with its kind and grade.
    func test26_aGradedSentenceIsListedInTheWordsDetail() throws {
        executionTimeAllowance = 120
        let app = sentenceCard("writeSentence")
        submitSentence(app, "今天天气很好")
        app.buttons["practice-knew"].tap()
        XCTAssertTrue(app.buttons["practice-done"].waitForExistence(timeout: 5))
        app.buttons["practice-done"].tap()
        try openWordDetail(app)
        let kept = element(app, "own-sentence")
        XCTAssertTrue(kept.waitForExistence(timeout: 10), "the detail lists the sentence")
        XCTAssertTrue(kept.label.contains("今天天气很好") && kept.label.contains("Knew"), "with its grade: \(kept.label)")
        XCTAssertEqual(element(app, "own-sentences-header").label, "Your sentences (1)")
    }

    /// Flow 6b and the list's rules: newest first, 20 of the 25 with the count, and a row goes only after the confirmation.
    func test27_keptSentencesAreNewestFirstCappedAndDeletedOnlyAfterConfirming() throws {
        executionTimeAllowance = 150
        let app = launch(capture: nil, extra: ["-uitest-seed-sentence", "YES", "-uitest-own-sentences", "25"])
        try openWordDetail(app)
        let header = element(app, "own-sentences-header")
        XCTAssertTrue(header.waitForExistence(timeout: 10))
        XCTAssertEqual(header.label, "Your sentences: newest 20 of 25", "the cap and the count")
        let first = element(app, "own-sentence")
        XCTAssertTrue(first.label.contains("kept 24"), "newest first: \(first.label)")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
        let delete = app.buttons["own-sentence-delete"].firstMatch
        delete.tap()
        let alert = app.alerts["Delete this sentence of yours?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "Delete asks first")
        alert.buttons["Cancel"].tap()
        XCTAssertEqual(header.label, "Your sentences: newest 20 of 25", "Cancel keeps it")
        XCTAssertTrue(element(app, "own-sentence").label.contains("kept 24"))
        delete.tap()
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["Delete"].tap()
        let gone = NSPredicate(format: "label == %@", "Your sentences: newest 20 of 24")
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: gone, object: header)], timeout: 10), .completed,
                       "the count drops after the confirmation; header \(header.label)")
        XCTAssertTrue(element(app, "own-sentence").label.contains("kept 23"), "the newest one is gone")
        XCTAssertTrue(app.staticTexts["天气"].exists || app.navigationBars["天气"].exists, "the word stays")
    }
}
