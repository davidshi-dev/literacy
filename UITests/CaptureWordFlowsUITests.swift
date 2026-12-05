import UIKit
import XCTest

/// The word flows of the capture-to-list screens, split from `CaptureFlowsUITests` so neither class nears the 600 s group
/// deadline: the word sheet (merge, split), a row's familiarity, filter, sort and search, a word's detail and level, and
/// speaking words and sentences (010-speak-words). Same stand-ins, same rules: each test seeds or captures what it needs.
@MainActor
final class CaptureWordFlowsUITests: CaptureFlowTestCase {
    /// The word sheet has no save controls and shows counts; merging then splitting moves the word.
    func test06_wordSheetMergeSplit() throws {
        let app = launch(capture: try fixture(.chinese))
        let passage = app.buttons["EN: 主屏幕与 App资源库"]
        tapWhenShown(passage, timeout: 20)
        XCTAssertTrue(app.navigationBars["Words"].waitForExistence(timeout: 5), "word sheet")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Save' OR label CONTAINS 'Add all'")).firstMatch.exists,
                       "no selection or save controls")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'seen ' OR label == 'new'")).firstMatch.exists,
                      "rows show new or a count")
        shot("word sheet")
        let first = app.staticTexts["主"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        swipeRowLeft(first)
        app.buttons["Merge ↓"].tap()
        let merged = app.staticTexts["主屏"]
        XCTAssertTrue(merged.waitForExistence(timeout: 5), "merged word shown")
        shot("merged")
        swipeRowLeft(merged)
        app.buttons["Split"].tap()
        XCTAssertTrue(app.staticTexts["主"].waitForExistence(timeout: 5), "split back into characters")
        XCTAssertFalse(app.staticTexts["主屏"].exists)
        app.buttons["Done"].tap()
        app.buttons["Close"].tap()
        XCTAssertGreaterThan(listCount(app), 0)
    }

    /// Familiarity is set from the list row in two taps and persists across a relaunch.
    func test07_familiarityFromRow() throws {
        let app = launch(capture: nil, extra: ["-uitest-seed", "3"])
        _ = listCount(app)
        let first = app.buttons.matching(NSPredicate(format: "label ENDSWITH '×'")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        let word = String(first.label.prefix { $0 != "," })
        first.buttons["Unfamiliar"].firstMatch.tap()          // tap 1: open the menu
        app.buttons["3 · Know"].tap()                          // tap 2: pick the level
        let tapped = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", word + ",")).firstMatch
        XCTAssertTrue(tapped.buttons["Know"].waitForExistence(timeout: 5), "level shown on the row of \(word)")
        app.terminate()
        app.launchArguments += ["-uitest-keep"]   // the relaunch must find the level
        app.launch()
        XCTAssertTrue(tapped.buttons["Know"].waitForExistence(timeout: 10), "\(word) keeps its level after relaunch")
    }

    /// Filter by familiarity, sort by most seen, search.
    func test08_filterSortSearch() throws {
        executionTimeAllowance = 120   // two captures or a long filter drag: over the 60 s default on a quiet machine
        let app = try collectChineseScreen(reseed: true)
        let total = listCount(app)
        try XCTUnwrap(row(app, "通用")).buttons["Unfamiliar"].firstMatch.tap()   // tap 1: open the menu
        app.buttons["3 · Know"].tap()                                            // tap 2: the only level-3 word
        XCTAssertTrue(app.buttons["Know"].firstMatch.waitForExistence(timeout: 5), "level shown on the row")
        // The helper drags and does not swipe: a swipe flings the list, and a tap on a list still coasting only stops it.
        let level3 = app.buttons["3"]
        scrollClearOfBars(app, level3, named: "the level-3 filter")
        level3.tap()
        XCTAssertTrue(level3.isSelected, "the level-3 filter is selected")
        XCTAssertTrue(waitForCount(app, 1), "only the level-3 word is listed")
        shot("filtered")
        app.buttons["All"].tap()
        XCTAssertTrue(waitForCount(app, total), "all words are listed again")

        // The list opens sorted by most seen; Newest stays a choice.
        let top = app.buttons.matching(NSPredicate(format: "label ENDSWITH '×'")).firstMatch
        XCTAssertTrue(top.waitForExistence(timeout: 5))
        XCTAssertFalse(top.label.hasSuffix(" 1×") || top.label.hasSuffix(", 1×"), "the most seen word comes first by default")
        let rows = app.buttons.matching(NSPredicate(format: "label ENDSWITH '×'"))
        let visibleRows = { (0..<min(rows.count, 8)).map { rows.element(boundBy: $0).label } }
        let mostSeenOrder = visibleRows()
        shot("most seen")
        app.buttons["Sort"].tap()
        tapWhenShown(app.buttons["Newest"], "Newest is still a choice", timeout: 5)
        // Newest orders by when a word was first collected, Most seen by sightings first: the screen's words were
        // not collected in order of their sightings, so the visible order must change.
        let newest = app.buttons.matching(NSPredicate(format: "label ENDSWITH '×'")).firstMatch
        XCTAssertTrue(newest.waitForExistence(timeout: 5))
        XCTAssertFalse(newest.label.hasPrefix("测试"), "the seeded word is older than the captured ones: \(newest.label)")
        XCTAssertNotEqual(visibleRows(), mostSeenOrder, "Newest reorders the list")
        shot("newest")

        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("screen")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH '幕,'")).firstMatch.waitForExistence(timeout: 5),
                      "a word whose definition mentions a screen is listed")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH '与,'")).firstMatch.exists, "other words are hidden")
        shot("search")
    }

    /// An entry lists its sightings, and can be deleted after confirming.
    func test09_detailAndDelete() throws {
        let app = try collectChineseScreen()
        let before = listCount(app)
        try XCTUnwrap(row(app, "通用")).coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        // Characters sits above Seen (022 #130), so the Seen header starts below the fold: wait for the detail, then scroll.
        XCTAssertTrue(app.staticTexts["breakdown-通"].waitForExistence(timeout: 5), "the breakdown shows")
        shot("detail")
        app.swipeUp()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Seen '")).firstMatch
            .waitForExistence(timeout: 5), "sightings section")
        tapWordAction(app, "Delete word")
        app.buttons["Delete"].tap()
        // The count says exactly this entry went; looking for the row again would scroll the whole list to prove it.
        XCTAssertTrue(waitForCount(app, before - 1), "the word is gone")
    }

    /// 024 Story 1: a collected word's row and detail show its level; a seeded word beyond the list says so.
    func test09b_theLevelShowsOnTheRowAndTheDetail() throws {
        executionTimeAllowance = 150
        let app = try collectChineseScreen(reseed: true)
        let listed = try XCTUnwrap(row(app, "通用"), "a word of the screen is listed")
        XCTAssertTrue(listed.label.contains("HSK 5"), "the row shows the level: \(listed.label)")
        shot("level-row")
        listed.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts["HSK 5"].waitForExistence(timeout: 5), "the detail shows the level beside the reading")
        shot("level-detail")
        app.navigationBars.buttons.firstMatch.tap()
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("测试")
        let seeded = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '测试'")).firstMatch
        XCTAssertTrue(seeded.waitForExistence(timeout: 10), "the seeded word is listed")
        XCTAssertTrue(seeded.label.contains("Beyond HSK"), "a word beyond the list says so: \(seeded.label)")
    }

    /// 001 Story 4: a word set to 5 stays on To Learn until it is reopened, then it is in Learned, which is searched and
    /// opened like To Learn and shows its own count; lowering the level there returns the word; the filter offers 1 to 4.
    func test23_aFullyFamiliarWordMovesToTheLearnedListAndBack() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-seed", "3"])
        XCTAssertEqual(listCount(app), 3)
        XCTAssertFalse(app.buttons["5"].exists, "the familiarity filter offers 1 to 4")
        XCTAssertTrue(app.buttons["4"].waitForExistence(timeout: 5))
        let first = app.buttons.matching(NSPredicate(format: "label ENDSWITH '×'")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        let word = String(first.label.prefix { $0 != "," })
        first.buttons["Unfamiliar"].firstMatch.tap()
        app.buttons["5 · Fully familiar"].tap()
        let tapped = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", word + ",")).firstMatch
        XCTAssertTrue(tapped.buttons["Fully familiar"].waitForExistence(timeout: 5), "the word stays on screen at 5")
        XCTAssertEqual(listCount(app), 3, "the count is not redrawn until the list is reopened")
        let search0 = app.searchFields.firstMatch
        search0.tap()
        search0.typeText("a")
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.buttons["learned-link"])
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 5), .completed, "the Learned link is hidden while the list is searched")
        search0.buttons["Clear text"].tap()
        tapWhenShown(app.navigationBars.buttons["Close"], "the search closes", timeout: 5)
        XCTAssertTrue(app.buttons["learned-link"].waitForExistence(timeout: 5), "and is back when the search is cleared")
        app.buttons["learned-link"].tap()
        let title = app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH 'Learned'")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10), "the Learned list opens")
        XCTAssertEqual(title.identifier, "Learned (1)", "its count is the words it shows")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", word + ",")).firstMatch.waitForExistence(timeout: 5))
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("zzzz")
        XCTAssertTrue(app.staticTexts["No matches"].waitForExistence(timeout: 5), "Learned is searched like To Learn")
        search.buttons["Clear text"].tap()
        tapWhenShown(app.navigationBars.buttons["Close"], "the search closes", timeout: 5)
        let learned = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", word + ",")).firstMatch
        XCTAssertTrue(learned.waitForExistence(timeout: 5))
        learned.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        let seen = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Seen '")).firstMatch
        scrollClearOfBars(app, seen, named: "the Seen header, below the characters")
        XCTAssertTrue(seen.waitForExistence(timeout: 5), "a word opens from Learned")
        app.navigationBars.buttons.firstMatch.tap()
        learned.buttons["Fully familiar"].firstMatch.tap()
        app.buttons["2 · Recognize"].tap()
        XCTAssertTrue(learned.buttons["Recognize"].waitForExistence(timeout: 5), "the row stays until the list is reopened")
        tapWhenShown(app.buttons["BackButton"], "the back button of Learned", timeout: 5)
        XCTAssertTrue(waitForCount(app, 3), "the word is back in To Learn")
        XCTAssertTrue(app.buttons["learned-link"].label.contains("(0)"), "and Learned is empty")
    }

    /// 010 stories 1 and 3: the speaker on a row asks for that word in the learning language's voice within 0.5 s, the
    /// row stays in the list, the control shows stop, and a second tap stops it.
    func test13_speakAWordFromTheList() throws {
        executionTimeAllowance = 90
        let app = launch(capture: nil, extra: ["-uitest-probes", "-uitest-seed", "3"])
        _ = listCount(app)   // a small list: every probe read walks the whole list
        let speak = app.buttons["Speak"].firstMatch
        XCTAssertTrue(speak.waitForExistence(timeout: 10) && speak.isHittable, "a speaker on a row")
        let tapped = ProcessInfo.processInfo.systemUptime
        speak.tap()
        let asked = speechRequests(app, waitingFor: 1)
        XCTAssertEqual(asked.count, 1, "one request")
        XCTAssertTrue(asked.first?.hasPrefix("zh-CN:") == true, "in the learning language's voice: \(asked)")
        let word = String(asked.first?.dropFirst("zh-CN:".count) ?? "")
        XCTAssertFalse(word.isEmpty)
        let delay = lastSpeechRequestUptime(app) - tapped
        XCTAssertLessThan(delay, 0.5, "speech is asked for within 0.5 s of the tap (\(delay) s)")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", word + ",")).firstMatch.exists,
                      "the row stays in the list")
        tapWhenShown(app.buttons["Stop speaking"].firstMatch, "it shows it is speaking", timeout: 3)
        XCTAssertTrue(app.buttons["Speak"].firstMatch.waitForExistence(timeout: 3), "stopped")
        XCTAssertTrue(speechActive(app, is: false), "the synthesizer was stopped")
    }

    /// Without a voice the speakers are off and one notice says how to add it.
    func test14_noVoiceDisablesSpeakersAndSaysWhy() throws {
        let app = launch(capture: nil, voice: "absent", extra: ["-uitest-seed", "3"])
        _ = listCount(app)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'voice is installed'")).firstMatch
            .waitForExistence(timeout: 5), "the notice")
        XCTAssertFalse(app.buttons["Speak"].firstMatch.isEnabled, "speakers are disabled")
    }

    /// 013: "Talk about this word" opens the same conversation as Practice's Talk, set-up screen first.
    func test30_talkAboutThisWordOpensTheConversation() throws {
        executionTimeAllowance = 120
        let app = try openWordSheet(.custom("talkabout", ["系统偏好设定"]), passage: "系统偏好设定", extra: ["-uitest-talk", "typed"])
        let row = app.buttons["Talk about this word"].firstMatch
        waitFor(row, "a collected word offers Talk about this word", timeout: 20)
        row.tap()
        tapWhenShown(app.buttons["conversation-start"], "the talk's set-up shows")
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "conversation-tutor").firstMatch.waitForExistence(timeout: 15), "the tutor speaks")
    }

    // MARK: 010-speak-words

    /// Captures `screen`, waits for the words to be collected and opens the first passage's word sheet.
    private func openWordSheet(_ screen: CaptureFixture, passage: String, voice: String = "present",
                               seed: Bool = false, extra: [String] = []) throws -> XCUIApplication {
        // `seed` starts with one seeded word in the list.
        let app = launch(capture: try fixture(screen), voice: voice,
                         extra: ["-uitest-probes"] + (seed ? ["-uitest-seed", "1"] : []) + extra)
        let button = app.buttons["EN: " + passage]
        tapWhenShown(button, "the passage is recognized and translated", timeout: 20)
        XCTAssertTrue(app.navigationBars["Words"].waitForExistence(timeout: 5), "the word sheet is showing")
        return app
    }

    /// Stories 1 and 2: the detail's speaker asks for the word, and going back stops it.
    func test17_theDetailSpeaksTheWordAndGoingBackStopsIt() throws {
        executionTimeAllowance = 90
        let app = launch(capture: nil, extra: ["-uitest-probes", "-uitest-seed", "3"])
        try openDetail(app, of: "测试1")
        app.buttons["Speak"].firstMatch.tap()
        XCTAssertEqual(speechRequests(app, waitingFor: 1), ["zh-CN:测试1"], "the word is asked for in its voice")
        XCTAssertTrue(speechActive(app, is: true), "it is speaking")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["Speak"].firstMatch.waitForExistence(timeout: 5), "back on the list")
        XCTAssertTrue(speechActive(app, is: false, timeout: 3), "going back stopped the speech")
        XCTAssertEqual(speechRequests(app).count, 1, "and nothing else was asked for")
    }

    /// Stories 1 and 2: from the passage, the passage's speaker is 2 taps (the passage, the speaker) and speaks the
    /// passage text; a word row's speaker then replaces it.
    func test18_aPassageThenAWordSpeakAndTheSecondReplacesTheFirst() throws {
        executionTimeAllowance = 120
        let passage = "蓝牙键盘连接说明"
        let app = try openWordSheet(.custom("speakpassage", [passage]), passage: passage)
        let title = app.staticTexts[passage]
        XCTAssertTrue(title.waitForExistence(timeout: 5), "the sheet shows the passage")
        let passageSpeaker = try speaker(app, beside: title)
        passageSpeaker.tap()   // the second tap since the passage
        XCTAssertEqual(speechRequests(app, waitingFor: 1), ["zh-CN:" + passage], "the passage text is asked for in its voice")
        XCTAssertEqual(passageSpeaker.label, "Stop speaking", "its control shows it is speaking")
        let controls = app.buttons.matching(NSPredicate(format: "label == 'Speak' OR label == 'Stop speaking'"))
        let word = controls.allElementsBoundByIndex.filter { $0.frame.minY > title.frame.maxY }
            .min { $0.frame.minY < $1.frame.minY }
        let wordSpeaker = try XCTUnwrap(word, "a word row's speaker")
        wordSpeaker.tap()
        let asked = speechRequests(app, waitingFor: 2)
        XCTAssertEqual(asked.count, 2)
        let spoken = String(asked.last?.dropFirst("zh-CN:".count) ?? "")
        XCTAssertTrue(asked.last?.hasPrefix("zh-CN:") == true && passage.hasPrefix(spoken) && !spoken.isEmpty,
                      "then the passage's first word, in the same voice: \(asked)")
        XCTAssertEqual(wordSpeaker.label, "Stop speaking", "the word is the one speaking")
        XCTAssertEqual(passageSpeaker.label, "Speak", "the passage's speech was replaced")
        XCTAssertTrue(speechActive(app, is: true))
    }

    /// Story 2: closing the word sheet while it speaks stops the speech.
    func test19_closingTheWordSheetStopsTheSpeech() throws {
        executionTimeAllowance = 120
        let passage = "蓝牙键盘连接说明"
        let app = try openWordSheet(.custom("speakclose", [passage]), passage: passage)
        let title = app.staticTexts[passage]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        try speaker(app, beside: title).tap()
        XCTAssertTrue(speechActive(app, is: true), "it is speaking")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 5), "back on the translated view")
        XCTAssertTrue(speechActive(app, is: false, timeout: 3), "closing the sheet stopped the speech")
    }

    /// Story 1: each sighting's sentence in a word's detail has a speaker; the second replaces the first.
    func test20_eachSightingSentenceSpeaksAndTheSecondReplacesTheFirst() throws {
        executionTimeAllowance = 240
        let first = "蓝牙键盘连接说明" + CaptureFixture.runMark, second = "蓝牙耳机配对设置" + CaptureFixture.runMark
        let screens = try fixture(.custom("sightingA", [first])) + ":" + fixture(.custom("sightingB", [second]))
        let app = launch(capture: screens, extra: ["-uitest-probes"])
        for passage in [first, second] {
            XCTAssertTrue(app.buttons["EN: " + passage].waitForExistence(timeout: 20), "\(passage) is translated")
            XCTAssertTrue(summary(app).waitForExistence(timeout: 10), "\(passage) collected")
            app.buttons["Close"].tap()
        }
        try openDetail(app, of: "蓝牙")
        /// Scrolls the sentence clear of both bars (a speaker under either is not tapped), then returns its speaker.
        /// Found again each time it is asked for: a speaker held across a scroll can point at another row.
        func speakerClearOfBar(_ passage: String) throws -> XCUIElement {
            let text = app.staticTexts[passage]
            scrollClearOfBars(app, text, named: passage)
            return try speaker(app, beside: text)
        }
        try speakerClearOfBar(first).tap()
        XCTAssertEqual(speechRequests(app, waitingFor: 1), ["zh-CN:" + first], "the first sentence is asked for")
        try speakerClearOfBar(second).tap()
        XCTAssertEqual(speechRequests(app, waitingFor: 2), ["zh-CN:" + first, "zh-CN:" + second], "then the second")
        XCTAssertEqual(try speakerClearOfBar(second).label, "Stop speaking")
        XCTAssertEqual(try speakerClearOfBar(first).label, "Speak", "the second replaced the first")
    }

    /// Story 3: with no voice installed, the word sheet and the word detail each have every speak control disabled and
    /// exactly one notice saying why and where to install a voice.
    func test22_noVoiceDisablesEverySpeakerOnTheWordSheetAndDetailWithOneNotice() throws {
        executionTimeAllowance = 240
        let passage = "蓝牙键盘连接说明"
        let app = try openWordSheet(.custom("novoice", [passage]), passage: passage, voice: "absent", seed: true)
        func expectOffWithOneNotice(_ screen: String) {
            let controls = app.buttons.matching(NSPredicate(format: "label == 'Speak' OR label == 'Stop speaking'"))
            XCTAssertTrue(controls.firstMatch.waitForExistence(timeout: 5), "\(screen) has speak controls")
            XCTAssertTrue(controls.allElementsBoundByIndex.allSatisfy { !$0.isEnabled }, "\(screen): every speaker is disabled")
            let notices = app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'voice is installed'"))
            XCTAssertTrue(notices.firstMatch.waitForExistence(timeout: 5), "\(screen) says why")
            XCTAssertEqual(notices.count, 1, "\(screen): exactly one notice")
            XCTAssertTrue(notices.firstMatch.label.contains("Spoken Content"), "\(screen) says where to install a voice")
        }
        expectOffWithOneNotice("the word sheet")
        app.buttons["Done"].tap()
        tapWhenShown(app.buttons["Close"], timeout: 5)
        try openDetail(app, of: "蓝牙")
        expectOffWithOneNotice("the word detail")
        app.terminate()
        // The word sheet's notice at the largest text size.
        let large = launch(capture: try fixture(.custom("novoice", [passage])), voice: "absent",
                           extra: ["-uitest-probes", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let button = large.buttons["EN: " + passage]
        tapWhenShown(button, "the passage is recognized and translated", timeout: 20)
        XCTAssertTrue(large.navigationBars["Words"].waitForExistence(timeout: 5), "the word sheet is showing")
        // Not `.textClipped`: it flags the passage text although the screenshot shows it fully wrapped (see the report).
        try large.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
    }
}
