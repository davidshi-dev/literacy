import UIKit
import XCTest

/// What the capture flows share: launching the app with the UI tests' stand-ins and a drawn screen to capture,
/// reading the list and the capture timings, and leaving the screen and its elements behind when a test fails.
@MainActor
class CaptureFlowTestCase: XCTestCase {
    var current: XCUIApplication?

    override func setUp() {
        continueAfterFailure = false
    }

    /// A failed test leaves what the screen showed and the elements on it, to see why.
    override func tearDown() { saveFailureEvidence(of: current) }

    // MARK: launching

    /// The app with the UI tests' stand-ins for what the simulator lacks (App/Testing/UITestProfile).
    /// `capture` is one drawn screen, or several joined with ":" that open one after another as each is closed.
    func launch(capture: String?, translator: String = "installed", voice: String = "present",
                extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-translator", translator, "-uitest-voice", voice] + extra
        // A fresh simulator would otherwise open on first-run setup, over the screen the flow is about.
        if !extra.contains("-uitest-fresh-setup") { app.launchArguments += ["-setupComplete", "YES"] }
        if let capture { app.launchEnvironment["LITERACY_DEBUG_CAPTURE"] = capture }
        app.launch()
        current = app
        return app
    }

    // MARK: the To Learn list

    /// The list row whose label starts with `word`, scrolled to the middle of the screen and settled, so a
    /// tap on it is not under the home indicator or the navigation bar. Bounded: at most 12 drags, each
    /// followed by a wait of at most 1 s for the row to stop moving. A row that cannot scroll that far (the
    /// end of a short list) is returned where it is, if it is hittable.
    func row(_ app: XCUIApplication, _ word: String) -> XCUIElement? {
        let match = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", word + ",")).firstMatch
        let height = app.frame.height
        for _ in 0..<12 {
            if match.exists, match.isHittable {
                let y = match.frame.midY
                // With the keyboard up the tab bar floats above it: the row must be clear of that too.
                let bar = app.buttons["tolearn-button"]
                let clearOfBar = !app.keyboards.firstMatch.exists || !bar.exists || match.frame.maxY < bar.frame.minY
                if y > height * 0.25, y < height * 0.65, clearOfBar { return match }
                // Drag the row towards the middle, by at most a third of the screen.
                let delta = min(max(y - height * 0.45, -height / 3), height / 3)
                let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5 + delta / height / 2))
                let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5 - delta / height / 2))
                let before = match.frame
                from.press(forDuration: 0.05, thenDragTo: to)
                settle(match, timeout: 1)
                if match.frame == before { return match }   // the list is at its end: it cannot go further
            } else {
                app.swipeUp()
            }
        }
        return match.exists && match.isHittable ? match : nil
    }

    /// Opens the detail of the list's row for `word` (the middle of the row, away from its speaker).
    func openDetail(_ app: XCUIApplication, of word: String) throws {
        let row = try XCTUnwrap(row(app, word), "\(word) is in the list")
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts["detail-title"].waitForExistence(timeout: 5), "the detail is showing")
    }

    /// A short drag from the row's right edge, which reveals its trailing swipe actions without
    /// running the first one.
    func swipeRowLeft(_ element: XCUIElement) {
        let start = element.coordinate(withNormalizedOffset: CGVector(dx: 5, dy: 0.5))
        let end = element.coordinate(withNormalizedOffset: CGVector(dx: 2, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: end)
    }

    func openMore(_ app: XCUIApplication, _ item: String) {
        let more = app.buttons["More"]
        XCTAssertTrue(more.waitForExistence(timeout: 10) && more.isHittable, "the More menu is reachable")
        more.tap()
        let entry = app.buttons[item]
        tapWhenShown(entry, "\(item) is in the More menu", timeout: 5)
    }

    func openReports(_ app: XCUIApplication) {
        tapWhenShown(app.buttons["Reports"], "the Reports button is next to Report", timeout: 10)
    }

    /// N from the list's "To Learn (N)" title.
    func listCount(_ app: XCUIApplication) -> Int {
        let title = app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH 'To Learn'")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10), "the To Learn list is showing")
        // "To Learn (26)", or "To Learn (1 of 26)" while a filter is on: the number shown is the first.
        let first = title.identifier.replacingOccurrences(of: ",", with: "").split(whereSeparator: { !$0.isNumber }).first
        return first.flatMap { Int($0) } ?? -1
    }

    /// The capture's "N words · M new" summary (a button when there are new words, plain text when there are none).
    func summary(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS ' new'")).firstMatch
    }

    /// Whether the list's title reaches `count` within 5 s.
    func waitForCount(_ app: XCUIApplication, _ count: Int) -> Bool {
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            let title = app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH 'To Learn'")).firstMatch
            if title.exists, title.identifier.replacingOccurrences(of: ",", with: "").split(whereSeparator: { !$0.isNumber }).first.flatMap({ Int($0) }) == count { return true }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return false
    }

    // MARK: timings and probes

    /// The capture's times in milliseconds by name (`TelemetryEvent.figures`), read from the one-point `timings` probe
    /// once collection has finished. The app must be launched with `-uitest-probes`.
    func figures(_ app: XCUIApplication, waitingFor keys: [String] = ["collect"], timeout: TimeInterval = 20) -> [String: Int] {
        let line = app.descendants(matching: .any).matching(identifier: "timings").firstMatch
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if line.exists, let value = line.value as? String, keys.allSatisfy({ value.contains("\($0)=") }) {
                return Self.parse(value)
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTFail("the timings probe never reported \(keys): \(String(describing: line.exists ? line.value : nil))")
        return [:]
    }

    /// "a=1 b=2" as a dictionary; also "max=40".
    static func parse(_ value: String) -> [String: Int] {
        Dictionary(uniqueKeysWithValues: value.split(separator: " ").compactMap { part -> (String, Int)? in
            let pair = part.split(separator: "=")
            guard pair.count == 2, let number = Int(pair[1]) else { return nil }
            return (String(pair[0]), number)
        })
    }

    /// The longest main-thread stall in ms since the last reset (launch with `-uitest-probes`).
    func longestStall(_ app: XCUIApplication) -> Int {
        let meter = app.descendants(matching: .any).matching(identifier: "stall-meter").firstMatch
        XCTAssertTrue(meter.waitForExistence(timeout: 10), "the stall meter is on screen")
        return Self.parse(meter.value as? String ?? "")["max"] ?? -1
    }

    /// How many passages the UI tests' translator has been asked for since launch (`-uitest-probes`).
    func engineRequests(_ app: XCUIApplication) -> Int {
        let probe = app.descendants(matching: .any).matching(identifier: "engine-passages").firstMatch
        XCTAssertTrue(probe.waitForExistence(timeout: 10), "the engine probe is on screen")
        return Int(probe.value as? String ?? "") ?? -1
    }

    // MARK: speech probes (`-uitest-probes`)

    private func probe(_ app: XCUIApplication, _ id: String) -> String {
        let element = app.descendants(matching: .any).matching(identifier: id).firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 10), "the \(id) probe is on screen")
        return element.value as? String ?? ""
    }

    /// What the UI tests' synthesizer was asked to say since launch, as "language:text".
    func speechRequests(_ app: XCUIApplication) -> [String] {
        let value = probe(app, "speech-requests")
        return value == "-" ? [] : value.components(separatedBy: "|")
    }

    /// The requests once there are `count`, or whatever there is after `timeout`.
    func speechRequests(_ app: XCUIApplication, waitingFor count: Int, timeout: TimeInterval = 5) -> [String] {
        let deadline = Date().addingTimeInterval(timeout)
        var asked = speechRequests(app)
        while asked.count < count, Date() < deadline {
            Thread.sleep(forTimeInterval: 0.1)
            asked = speechRequests(app)
        }
        return asked
    }

    /// `ProcessInfo.systemUptime` when the latest request was made: the same clock as the test's.
    func lastSpeechRequestUptime(_ app: XCUIApplication) -> TimeInterval { TimeInterval(probe(app, "speech-asked-at")) ?? 0 }

    func voiceLookups(_ app: XCUIApplication) -> Int { Int(probe(app, "voice-lookups")) ?? -1 }

    /// Whether the synthesizer is speaking now, once it has settled: for up to `timeout` seconds it is asked again
    /// until it says `expected`.
    func speechActive(_ app: XCUIApplication, is expected: Bool, timeout: TimeInterval = 3) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if (probe(app, "speech-active") == "1") == expected { return true }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return false
    }

    /// The speak control on the same row as `text` (a speaker is drawn beside the text it reads).
    func speaker(_ app: XCUIApplication, beside text: XCUIElement) throws -> XCUIElement {
        let band = text.frame
        let controls = app.buttons.matching(NSPredicate(format: "label == 'Speak' OR label == 'Stop speaking'"))
        return try XCTUnwrap(controls.allElementsBoundByIndex.first { $0.frame.midY >= band.minY && $0.frame.midY <= band.maxY },
                             "a speak control beside \(text.label)")
    }

    /// Captures the Chinese settings screen (a no-op for the list when it was captured already), waits for the words to be
    /// collected and closes the capture, leaving the To Learn list. `reseed` first seeds one word,
    /// so the list is not empty.
    func collectChineseScreen(reseed: Bool = false) throws -> XCUIApplication {
        let app = launch(capture: try fixture(.chinese), extra: reseed ? ["-uitest-seed", "1"] : [])
        XCTAssertTrue(app.buttons["EN: 辅助功能"].waitForExistence(timeout: 20), "recognized and translated passage")
        // The summary shows new words; a screen captured before has none, so this wait may run out (bounded) and the
        // list's size says whether the words are in.
        _ = summary(app).waitForExistence(timeout: 10)
        app.buttons["Close"].tap()
        XCTAssertNotNil(row(app, "通用"), "a word from the screen is in To Learn")
        return app
    }

    /// Opens the "…" menu of a sighting row in a word's detail and taps `item` ("Report a mistake" or "Delete sentence").
    func tapSentenceAction(_ app: XCUIApplication, _ item: String) {
        let menu = app.buttons["Sentence actions"].firstMatch
        scrollClearOfBars(app, menu, named: "the sentence menu, below the characters")
        tapWhenShown(menu, "the sighting has a menu", timeout: 10)
        tapWhenShown(app.buttons[item], timeout: 5)
    }

    /// Scrolls `element` (any static text or button of a row, or of a sheet) wholly between the navigation bar and the
    /// bottom bar, which would take a tap: an element only partly on screen can report itself hittable while its centre
    /// is under a bar. Fast swipes find a row a lazy list has not built yet (25 up, then down); short drags then bring
    /// it clear. Bounded at 60 steps; asserts by `name` that it got there.
    func scrollClearOfBars(_ app: XCUIApplication, _ element: XCUIElement, named name: String) {
        // Read again each time: a large title collapses as the list scrolls, which moves the navigation bar's bottom.
        // The photo button tops the bottom bar. It is not hittable under a sheet (the screen's bottom is the limit then),
        // nor when the element lies over it: that is the bar the element has to clear, so it counts as showing.
        func bars() -> (navBottom: CGFloat, barTop: CGFloat) {
            let photo = app.buttons["photoButton"]
            let barShows = photo.exists && (photo.isHittable || (element.exists && element.frame.intersects(photo.frame)))
            return (app.navigationBars.firstMatch.frame.maxY,
                    barShows ? photo.frame.minY : app.windows.firstMatch.frame.maxY)
        }
        func clear() -> Bool {
            let (navBottom, barTop) = bars()
            return element.exists && element.isHittable && element.frame.minY > navBottom && element.frame.maxY < barTop
        }
        func drag(_ from: CGFloat, _ to: CGFloat) {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to)),
                       withVelocity: .default, thenHoldForDuration: 0.5)   // the hold stops the list coasting before a tap
        }
        for step in 0..<60 {
            if clear() { break }
            if element.exists { element.frame.maxY > bars().barTop ? drag(0.7, 0.4) : drag(0.4, 0.7) }
            else if step < 25 { app.swipeUp(velocity: .fast) } else { app.swipeDown(velocity: .fast) }
        }
        XCTAssertTrue(clear(), "\(name) is on screen between the bars (\(bars().navBottom) to \(bars().barTop))")
    }

    func fixture(_ screen: CaptureFixture) throws -> String { try screen.write() }

    /// Whether `element` is gone within 5 s. (The list's title is not used here: while the search field is active the
    /// bar can show the field instead of the title.)
    func disappears(_ element: XCUIElement) -> Bool {
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            if !element.exists { return true }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return false
    }

    /// Launches with `seed` words and narrows the list to them, which earlier runs on this simulator may have left below others.
    func openSeededWord(seed: String) -> (app: XCUIApplication, word: XCUIElement) {
        let app = launch(capture: nil, extra: ["-uitest-seed", seed])
        let search = app.searchFields.firstMatch
        tapWhenShown(search, "the list has a search field", timeout: 15)
        search.typeText("测试")
        let word = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '测试'")).firstMatch
        if !word.waitForExistence(timeout: 5) {   // the first keystrokes after a cold launch are sometimes dropped
            search.buttons["Clear text"].tap()
            search.typeText("测试")
        }
        XCTAssertTrue(word.waitForExistence(timeout: 10), "a seeded word is listed")
        return (app, word)
    }
}

/// A phone-sized white image with lines of text the app can read, drawn by the test so the simulator's language
/// doesn't matter.
struct CaptureFixture {
    let name: String
    let lines: [String]
    /// The first line sits below the status-bar strip a phone screenshot has and a capture does not read.
    static let firstLineY: CGFloat = 220
    /// Upper bound of the status-bar strip's share of a screenshot's height across the simulators.
    static let stripShare: CGFloat = 0.08
    var firstY: CGFloat = firstLineY
    var step: CGFloat = 150
    var fontSize: CGFloat = 64
    var size = CGSize(width: 1206, height: 2622)
    /// Lines fill the columns top to bottom row by row, so a long list stays within a height Vision reads.
    var columns = 1

    static let english = CaptureFixture(name: "english", lines: ["Hello world, nothing to learn here"], firstY: 500)
    /// A settings-like list: separate lines, each its own passage, one of them mixed with Latin letters.
    static let chinese = CaptureFixture(name: "chinese", lines: [
        "通用", "主屏幕与 App资源库", "辅助功能", "相机", "墙纸", "屏幕使用时间", "搜索", "电池",
        "隐私与安全性", "显示与亮度", "控制中心", "语音控制", "通知", "声音与触感"])
    static let outline: CaptureFixture = CaptureFixture(name: "outline", lines: [
        "蓝牙键盘说明", "无线网络密码", "打印机队列清单"].map { $0 + runMark }, firstY: 500, step: 200)
    static let missingPack = CaptureFixture(name: "missingPack", lines: ["软件更新说明", "日期与时间设置"], firstY: 500, step: 200)
    static let failing = CaptureFixture(name: "failing", lines: ["键盘与输入法", "语言与地区设置"], firstY: 500, step: 200)

    /// Four random Chinese numerals, new for each test run: a passage ending in them has never been stored, so a
    /// capture of it is translated by the engine whatever earlier runs left in the list.
    static let runMark = String((0..<4).map { _ in Array("零一二三四五六七八九").randomElement()! })

    /// Fourteen passages no other screen has: a capture that has to be translated by the engine.
    static let timingA = CaptureFixture(name: "timingA", lines: [
        "日程安排提醒", "工作日志记录", "旅行计划清单", "购物清单管理", "健身训练计划", "阅读书籍笔记", "家庭账单统计",
        "会议记录整理", "学习进度报告", "天气预报设置", "邮件分类规则", "照片整理相册", "音乐播放列表", "地图导航收藏"]
        .map { $0 + runMark })
    /// `count` distinct lines spaced two lines apart so none joins into a paragraph, on a tall image the way a
    /// long list or page is.
    static func list(_ name: String, count: Int) -> CaptureFixture {
        let first = Array("设置通知声音密码地图音乐相册日历邮件")
        let second = Array("说明记录管理计划统计")
        let lines = (0..<count).map { i in
            "\(first[i % first.count])\(first[(i / first.count + 3) % first.count])\(second[i % second.count])\(second[(i / 7 + 2) % second.count])项目\(i / 10)\(i % 10)"
        }
        let columns = count > 40 ? 2 : 1
        let rows = (count + columns - 1) / columns
        // The cut is a share of the image height (at most `stripShare` on any phone), so the margin grows with the list.
        let body = CGFloat(rows) * 90 + 60
        let top = max(CaptureFixture.firstLineY, (body * CaptureFixture.stripShare / (1 - CaptureFixture.stripShare)).rounded(.up) + 20)
        return CaptureFixture(name: name, lines: lines, firstY: top, step: 90, fontSize: 30,
                              size: CGSize(width: 1206, height: top + CGFloat(rows) * 90 + 60), columns: columns)
    }
    /// The 70-passage screen of the stall check (`test04` and `tools/test.sh`'s launch without XCUITest, which draws the
    /// same image through `StallFixtureUITests`).
    static let seventy = list("seventy", count: 70)
    /// A second screen of fourteen passages no other has, for a test that needs a cold capture of its own.
    static let timingB = CaptureFixture(name: "timingB", lines: [
        "打印队列管理", "扫描文件存档", "传真发送记录", "网络共享设置", "蓝牙设备列表", "无线网络密码", "移动热点开关",
        "飞行模式提示", "勿扰模式时间", "专注模式过滤", "屏幕录制权限", "相册隐私控制", "定位服务授权", "通知预览方式"]
        .map { $0 + runMark })
    /// Seven of `base`'s lines (stored translations), three single dictionary words (glosses) and two new lines,
    /// so 10 of 12 passages need no engine.
    static func mostlyKnown(of base: CaptureFixture) -> CaptureFixture {
        CaptureFixture(name: "mostlyKnown-\(base.name)",
                       lines: Array(base.lines.prefix(7)) + ["相机", "墙纸", "电池", "热键功能映射" + runMark, "语音备忘录整理" + runMark])
    }
    static func custom(_ name: String, _ lines: [String]) -> CaptureFixture { CaptureFixture(name: name, lines: lines, firstY: 500, step: 200) }

    func write() throws -> String {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: fontSize), .foregroundColor: UIColor.black]
            for (i, text) in lines.enumerated() {
                let x = 80 + CGFloat(i % columns) * (size.width - 160) / CGFloat(columns)
                (text as NSString).draw(at: CGPoint(x: x, y: firstY + CGFloat(i / columns) * step), withAttributes: attrs)
            }
        }
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appending(path: "fixture-\(name).png")
        try XCTUnwrap(image.pngData()).write(to: url)
        return url.path
    }
}
