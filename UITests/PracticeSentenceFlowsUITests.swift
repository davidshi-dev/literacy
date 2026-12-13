import XCTest

/// The hint and sentence-card flows of practice (011-word-practice stories 9 and 10), split from `PracticeFlowsUITests`
/// so neither class nears the 600 s group deadline. Same seeded list; each test launches the app once.
@MainActor
final class PracticeSentenceFlowsUITests: PracticeFlowTestCase {
    // MARK: Story 9: the hint

    /// A session on 天气 (one sighting, so the bank's sentences are the other examples) asking only `kinds`.
    private func practiceWord(_ kinds: String, extra: [String] = ["-uitest-seed-sentence", "YES"]) -> XCUIApplication {
        let app = launch(capture: nil, extra: extra + ["-uitest-practice-kinds", kinds])
        openPractice(app)
        start(app)
        return app
    }

    /// Story 8: any card has Feedback; the report form opens holding the card's word and kind, picks bug or feature, and saves.
    func test40_aCardHasFeedbackThatFilesAReport() throws {
        executionTimeAllowance = 120
        let app = practiceWord("writeReading")
        tapWhenShown(app.buttons["practice-feedback"], "the card has Feedback", timeout: 10)
        XCTAssertTrue(app.navigationBars["Report"].waitForExistence(timeout: 5), "the report form opens")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '天气' AND label CONTAINS 'writeReading'")).firstMatch
            .waitForExistence(timeout: 5), "it holds the card's word and kind")
        app.buttons["Feature"].tap()
        let note = app.textFields["Describe it"]
        XCTAssertTrue(note.waitForExistence(timeout: 5)); note.tap(); note.typeText("more cards")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.textFields["practice-reading-field"].waitForExistence(timeout: 5), "back on the card")
    }

    /// A write card: Hint shows one highlighted sentence, with no reading or translation; a second tap adds the reading aid, then it is used up; grading is as usual.
    func test13_aWriteCardsHintShowsASentenceThenItsReadingAidAndGradingIsUnchanged() throws {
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
        XCTAssertTrue(hint.isEnabled, "a second tap adds the reading aid")
        hint.tap()
        let aid = app.staticTexts["practice-hint-reading"]
        XCTAssertTrue(aid.waitForExistence(timeout: 5), "the second tap shows the reading aid")
        XCTAssertFalse(aid.label.isEmpty)
        XCTAssertFalse(hint.isEnabled, "after the aid the control is used up")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
        app.textFields["practice-reading-field"].tap()
        app.textFields["practice-reading-field"].typeText("tian1 qi4")
        app.buttons["practice-check"].tap()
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

    /// Story 9: a hint's sentence is hidden after a confirmation (cancelling keeps it); the hint never shows it again.
    func test18_aHintsSentenceCanBeHiddenAndNeverComesBack() throws {
        executionTimeAllowance = 120
        let app = practiceWord("read")
        let sentence = app.staticTexts["practice-sentence"]
        XCTAssertTrue(sentence.waitForExistence(timeout: 10))
        let hint = app.buttons["practice-hint"]
        hint.tap()
        let hinted = sentence.label
        let hide = app.buttons["practice-hide-sentence"]
        tapWhenShown(hide, "a hinted sentence has a hide", timeout: 5)
        XCTAssertEqual(hide.label, "Hide this sentence")
        tapWhenShown(app.buttons["Cancel"], timeout: 5)
        XCTAssertEqual(sentence.label, hinted, "cancelling keeps it")
        hide.tap()
        tapWhenShown(app.buttons["Hide"], timeout: 5)
        for _ in 0..<6 {
            guard hint.waitForExistence(timeout: 5), hint.isEnabled else { break }
            hint.tap()
            XCTAssertNotEqual(sentence.label, hinted, "a hidden sentence is not a hint again")
        }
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
        tapWhenShown(delete, "the owner's own sentence has a delete", timeout: 5)
        tapWhenShown(app.buttons["Cancel"], "it asks first", timeout: 5)
        XCTAssertEqual(sentence.label, own, "cancelling keeps it")
        delete.tap()
        tapWhenShown(app.buttons["Delete"], timeout: 5)
        XCTAssertTrue(labelChanges(sentence, from: own), "the library's sentence replaces it")
        XCTAssertTrue(sentence.label.contains("天气"))
        XCTAssertFalse(delete.waitForExistence(timeout: 2), "a library sentence has no delete")
        app.buttons["practice-reveal"].tap()
        tapWhenShown(app.buttons["practice-knew"], "the card is graded as usual", timeout: 5)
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
        tapWhenShown(report, "the owner's own sentence has a Report", timeout: 5)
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
        let app = practiceWord("writeReading", extra: ["-uitest-seed", "3"])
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
        XCTAssertGreaterThanOrEqual(ms, 3500, "the probe carries the comment's time from submitting; value \(String(describing: probe.value))")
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
        XCTAssertTrue(element(app, "practice-gap-translation").exists, "above it, the sentence's translation")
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
        tapWhenShown(field, timeout: 10)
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
}
