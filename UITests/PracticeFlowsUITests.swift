import XCTest

/// Practice (011-word-practice) on the seeded list: every word has the reading "cè shì" and the meaning
/// "test meaning N". Each test launches the app once. The hint and sentence cards are in `PracticeSentenceFlowsUITests`.
@MainActor
final class PracticeFlowsUITests: PracticeFlowTestCase {
    /// Story 1 and Story 2: one tap opens practice, one more shows the first card; a read card takes a reveal and a grade.
    func test01_theFirstCardIsTwoTapsAwayAndAReadCardTakesTwo() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-seed", "12"])
        openPractice(app)
        XCTAssertTrue(app.otherElements["practice-counts"].waitForExistence(timeout: 10)
                      || app.staticTexts["due now"].waitForExistence(timeout: 2), "the counts are shown")
        start(app)
        let reveal = app.buttons["practice-reveal"]
        tapWhenShown(reveal, "the first card is a read card", timeout: 5)
        tapWhenShown(app.buttons["practice-knew"], "revealing shows the grades", timeout: 5)
        XCTAssertTrue(app.textFields["practice-reading-field"].waitForExistence(timeout: 5),
                      "the next card is a write-the-reading card")
    }

    /// Stories 3, 4 and 5: write the reading, choose a meaning, then "I know this" and undo.
    func test02_writeChooseAndKnowThisWithUndo() throws {
        executionTimeAllowance = 150
        let app = launch(capture: nil, extra: ["-uitest-seed", "12"])
        openPractice(app)
        start(app)
        app.buttons["practice-reveal"].tap()
        app.buttons["practice-knew"].tap()

        let field = app.textFields["practice-reading-field"]
        tapWhenShown(field, timeout: 5)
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
        tapWhenShown(undo, "undo is offered right after", timeout: 5)
        XCTAssertTrue(app.buttons["practice-reveal"].waitForExistence(timeout: 5), "the word is asked again")
        XCTAssertFalse(undo.exists, "undo is spent")
    }

    /// Story 1, 8: wrong answers show the right reading, "Don't know" counts wrong, and leaving ends the session with no confirmation.
    func test03_dontKnowThenLeave() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-seed", "12"])
        openPractice(app)
        start(app)
        app.buttons["practice-reveal"].tap()
        app.buttons["practice-forgot"].tap()
        tapWhenShown(app.buttons["practice-dont-know"], timeout: 5)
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
        let app = launch(capture: nil, extra: ["-uitest-seed", "3"])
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
        scrollClearOfBars(app, read, named: "the read control")
        XCTAssertEqual(read.value as? String, "1", "Read is still on")
        XCTAssertFalse(read.isEnabled, "the last kind can't be turned off")
        XCTAssertTrue(app.staticTexts["At least one kind of card stays on."].exists, "and says why")
        // Put them back for the next launch (the choices live in the shared defaults).
        others.forEach(flip)
    }

    /// Story 10: the four sentence kinds are listed, on by default, and each can be turned off.
    func test04b_theFourSentenceKindsAreListedAndOnByDefault() throws {
        executionTimeAllowance = 90
        let app = launch(capture: nil, extra: ["-uitest-seed", "3"])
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

    /// A form switch is turned by its control at the row's trailing edge; the middle of the row is its label.
    private func flip(_ toggle: XCUIElement) {
        scrollClearOfBars(XCUIApplication(), toggle, named: toggle.label)
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
    }

    /// Looks: practice at the largest text size.
    func test05_accessibilityAtTheLargestTextSize() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-seed", "3", "-UIPreferredContentSizeCategoryName",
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
        let app = launch(capture: nil, extra: ["-uitest-seed", "3"])
        openPractice(app)
        start(app)
        app.buttons["practice-reveal"].tap()
        app.buttons["practice-knew"].tap()
        let field = app.textFields["practice-reading-field"]
        tapWhenShown(field, timeout: 5)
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
        let app = launch(capture: nil, extra: ["-uitest-seed", "3"])
        openPractice(app)
        start(app)
        app.buttons["practice-reveal"].tap()
        XCTAssertTrue(app.buttons["practice-word"].waitForExistence(timeout: 5))
        let word = app.buttons["practice-word"].label
        app.buttons["practice-knew"].tap()
        // The rest are marked known until the session ends (three words, then the part cards that come due like words).
        for _ in 0..<12 where !app.buttons["practice-done"].exists {
            let know = app.buttons["practice-know"], part = app.buttons["practice-part-right"]
            if know.waitForExistence(timeout: 3) { know.tap() } else if part.exists { part.tap() }
        }
        XCTAssertTrue(app.descendants(matching: .any)["practice-summary"].waitForExistence(timeout: 5)
                      || app.buttons["practice-done"].waitForExistence(timeout: 5), "the summary is shown")
        XCTAssertTrue(app.staticTexts["Cards answered"].exists)
        XCTAssertTrue(app.staticTexts["Familiarity changed"].exists, "the words set to known are listed")
        app.buttons["practice-done"].tap()
        let row = try XCTUnwrap(row(app, word), "the practised word is in the list")
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts["Next due"].waitForExistence(timeout: 5), "the detail shows when the word is next due")
        XCTAssertTrue(app.staticTexts["Read the word where you met it"].exists, "and the answer given")
    }

    /// 022 Story 3: a part card (a part and its meanings) is asked in due order with the word cards; a right answer counts in the summary.
    func test09b_aPartCardIsAskedLikeAWordCardAndCountsInTheSummary() throws {
        executionTimeAllowance = 150
        let app = launch(capture: nil, extra: ["-uitest-seed", "8"])
        openPractice(app)
        start(app)
        let part = app.staticTexts["practice-part"]
        for _ in 0..<8 {
            let know = app.buttons["practice-know"]
            tapWhenShown(know, "a word card offers I know this", timeout: 10)
            if part.exists { break }
        }
        XCTAssertTrue(part.waitForExistence(timeout: 10), "a part card follows the word cards (never-asked parts tie with new words, the word goes first)")
        XCTAssertGreaterThan(app.buttons.matching(identifier: "practice-part-wrong").count, 0, "the part card offers other meanings")
        app.buttons["practice-part-right"].tap()
        for _ in 0..<40 where !app.descendants(matching: .any)["practice-summary"].exists {
            let right = app.buttons["practice-part-right"], know = app.buttons["practice-know"]
            if right.exists { right.tap() } else if know.exists { know.tap() } else { _ = app.descendants(matching: .any)["practice-summary"].waitForExistence(timeout: 1) }
        }
        XCTAssertTrue(app.descendants(matching: .any)["practice-summary"].waitForExistence(timeout: 10), "the summary is shown")
        // Word cards were only marked known; the part cards (each answered right) are the answers.
        let answered = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Cards answered, '")).firstMatch
        XCTAssertTrue(answered.exists, "the summary counts the answered cards")
        let count = answered.label.dropFirst("Cards answered, ".count)
        XCTAssertNotEqual(count, "0", "a part answer is counted")
        XCTAssertTrue(app.staticTexts["Right, \(count)"].exists, "and every part answer was right")
    }

    /// 010 stories 2 and 3: the card's speaker asks for the word, and leaving practice stops it.
    func test10_leavingPracticeWhileTheWordSpeaksStopsIt() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-seed", "3", "-uitest-probes"])
        openPractice(app)
        start(app)
        app.buttons["practice-reveal"].tap()
        let speak = app.buttons["Speak"].firstMatch
        tapWhenShown(speak, "the revealed card has a speaker", timeout: 5)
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
        let app = launch(capture: nil, voice: "absent", extra: ["-uitest-seed", "3"])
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
        let app = launch(capture: nil, extra: ["-uitest-probes", "-uitest-seed", "100"])
        XCTAssertTrue(waitForCount(app, 100), "the seeded list is showing")
        XCTAssertTrue(app.buttons["Speak"].firstMatch.waitForExistence(timeout: 10), "its rows are drawn")
        let drawn = voiceLookups(app)
        XCTAssertLessThanOrEqual(drawn, 1, "at most one voice lookup after the list draws")
        for _ in 0..<4 { app.swipeUp() }
        XCTAssertEqual(voiceLookups(app), drawn, "scrolling made none")
        let speak = app.buttons["Speak"].firstMatch
        tapWhenShown(speak, timeout: 5)
        XCTAssertEqual(speechRequests(app, waitingFor: 1).count, 1, "a control still speaks")
    }

    /// 024 Story 3: the To Learn list's level picker sets where new words start, 1 tap after it opens, and the next card follows.
    /// 天气 is HSK 1 and 公园 is HSK 2, so the default starts with 天气 and a start level above HSK 1 starts with 公园.
    func test20_theStartLevelPickerSetsTheNextCardAndIsReadableAtLargeText() throws {
        executionTimeAllowance = 150
        let app = launch(capture: nil, extra: ["-uitest-seed-sentence", "PAIR", "-UIPreferredContentSizeCategoryName",
                                               "UICTContentSizeCategoryAccessibilityXXXL"])
        let picker = app.buttons["start-level-picker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 15), "To Learn has the level picker")
        XCTAssertTrue(picker.label.contains("HSK 1"), "the default is HSK 1: \(picker.label)")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
        picker.tap()
        tapWhenShown(app.buttons["HSK 2"], "the picker lists HSK 2", timeout: 5)   // the one tap that sets it
        XCTAssertTrue(app.buttons["start-level-picker"].label.contains("HSK 2"), "the choice shows")
        app.buttons["practice-button"].tap()
        start(app)
        tapWhenShown(app.buttons["practice-reveal"], "the first card is asked", timeout: 10)
        XCTAssertTrue(app.buttons["practice-word"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["practice-word"].label, "公园", "the next card follows the level, not HSK 1's 天气")
    }

    /// 024 Story 4: ticking a theme in the To Learn list brings that theme's words into the next cards, 1 tap after the menu opens.
    /// From HSK 2: 公园 first, then below words in age order (天气, 学校); with the school theme ticked, 学校 takes the second turn.
    func test21_aTickedThemeBringsItsWordsIntoTheNextCards() throws {
        executionTimeAllowance = 150
        let app = launch(capture: nil, extra: ["-uitest-seed-sentence", "TRIO"])
        let level = app.buttons["start-level-picker"]
        XCTAssertTrue(level.waitForExistence(timeout: 15), "To Learn has the level picker")
        level.tap()
        tapWhenShown(app.buttons["HSK 2"], "the picker lists HSK 2", timeout: 5)
        let themes = app.buttons["theme-picker"]
        XCTAssertTrue(themes.waitForExistence(timeout: 5), "the theme picker is beside the level picker")
        themes.tap()
        tapWhenShown(app.buttons["School"], "the menu lists School, capitalised", timeout: 5)
        XCTAssertTrue(app.buttons["theme-picker"].label.contains("School"), "the choice shows: \(app.buttons["theme-picker"].label)")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .textClipped])   // the pickers side by side
        app.buttons["practice-button"].tap()
        start(app)
        // The first card is the level's own word; the school theme's word takes the next turn (a sentence card, so no reveal).
        tapWhenShown(app.buttons["practice-reveal"], "a card is asked", timeout: 10)
        XCTAssertEqual(app.buttons["practice-word"].label, "公园")
        tapWhenShown(app.buttons["practice-know"], "the word is marked known, which moves on", timeout: 5)
        XCTAssertTrue(app.staticTexts["学校"].waitForExistence(timeout: 10), "the theme's word is the next card")
    }
}
