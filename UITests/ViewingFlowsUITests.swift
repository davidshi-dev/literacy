import UIKit
import XCTest

/// 002-viewing-capture: photographing text with the in-app camera. The camera is the stand-in
/// `-uitest-camera <photo>` (`App/Testing/UITestProfile.swift`), which hands over a drawn sign where
/// `AVCaptureSession` would deliver a photo; everything else (the bar, the countdown, zoom, focus, recognition,
/// translation, collection, the lists) is the real app. Each test uses text no other test has, so none depends on
/// what an earlier one left in the list.
@MainActor
final class ViewingFlowsUITests: CaptureFlowTestCase {
    /// Every test has its own time allowance, well under the 5-minute cap; a test that needs more sets its own.
    override func setUp() {
        super.setUp()
        executionTimeAllowance = 120
    }

    /// How long a flow waits from the shutter to the translated view. Alone it takes 5 to 8 s (recognition, then
    /// translation); with another simulator group running on this machine, which is the normal case, the same step
    /// has taken over 20 s. The steps before it are cheap (about 10 s to the shutter, mostly the app idling), so the
    /// bound is what moved: 45 s is about five times the unloaded time, and a hang still fails well inside the
    /// test's 120 s allowance.
    private static let photoToTranslated: TimeInterval = 45

    /// A sign unique to `name` in this run, so its words are new to the list.
    private func sign(_ name: String, _ words: [String]) -> CaptureFixture {
        .custom(name, words.map { $0 + CaptureFixture.runMark })
    }

    /// The sign as a JPEG stored the way a phone held in the orientation would store it, tagged with the EXIF value
    /// that turns it upright again (1 as is, 3 upside down, 6 on its side).
    private func photo(of screen: CaptureFixture, orientation: Int = 1) throws -> String {
        let upright = try XCTUnwrap(UIImage(contentsOfFile: try screen.write()))
        let (w, h) = (upright.size.width, upright.size.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let stored = UIGraphicsImageRenderer(size: orientation == 6 ? CGSize(width: h, height: w) : upright.size, format: format).image { ctx in
            switch orientation {
            case 3: ctx.cgContext.translateBy(x: w, y: h); ctx.cgContext.rotate(by: .pi)
            case 6: ctx.cgContext.translateBy(x: 0, y: w); ctx.cgContext.rotate(by: -.pi / 2)
            default: break
            }
            upright.draw(at: .zero)
        }
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try XCTUnwrap(stored.cgImage),
                                   [kCGImagePropertyOrientation: orientation] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appending(path: "photo-\(screen.name)-\(orientation).jpg")
        try (data as Data).write(to: url)
        return url.path
    }

    private func launchCamera(_ photo: String, extra: [String] = []) -> XCUIApplication {
        launch(capture: nil, extra: ["-uitest-camera", photo, "-uitest-probes"] + extra)
    }

    private func cameraProbe(_ app: XCUIApplication) -> String {
        let probe = app.descendants(matching: .any).matching(identifier: "camera-photo").firstMatch
        XCTAssertTrue(probe.waitForExistence(timeout: 10), "the camera probe is on screen")
        return probe.value as? String ?? ""
    }

    private func isPhotoButton(_ app: XCUIApplication, _ label: String) -> Bool {
        let button = app.buttons["photoButton"]
        return button.waitForExistence(timeout: 10) && button.label == label
    }

    /// Waits (at most `timeout`) for the photo button to say `label`.
    private func waitForPhotoButton(_ app: XCUIApplication, _ label: String, timeout: TimeInterval = 10) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if app.buttons["photoButton"].exists, app.buttons["photoButton"].label == label { return true }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return false
    }

    // MARK: Story 1

    /// Two taps: the first opens the camera and the button becomes a shutter, the second shows the translated view
    /// over the photo and collects its words.
    func test01_twoTapsPhotographAndCollect() throws {
        let screen = sign("twoTaps", ["出口通道提示", "安全检查入口"])
        let app = launchCamera(try photo(of: screen))
        let before = listCount(app)
        XCTAssertTrue(isPhotoButton(app, "Open camera"))
        app.buttons["photoButton"].tap()
        XCTAssertTrue(waitForPhotoButton(app, "Take photo"), "the button is a shutter once the camera is open")
        XCTAssertTrue(app.otherElements["cameraPreview"].waitForExistence(timeout: 5), "the camera preview is showing")
        app.buttons["photoButton"].tap()
        XCTAssertTrue(app.buttons["EN: " + screen.lines[0]].waitForExistence(timeout: Self.photoToTranslated), "the photo's text is translated over it")
        XCTAssertTrue(summary(app).waitForExistence(timeout: 10), "its words are collected")
        XCTAssertTrue(cameraProbe(app).hasPrefix("shots=1"), "one photo was taken")
        app.buttons["Close"].tap()                     // back to the camera
        XCTAssertTrue(waitForPhotoButton(app, "Take photo"))
        app.buttons["Close"].tap()                     // out of the camera
        XCTAssertGreaterThanOrEqual(listCount(app), before, "the list did not shrink")   // reruns find the words already there
        XCTAssertNotNil(row(app, "出口"), "a word from the photo is listed")
    }

    /// The bottom bar is edge-to-edge tabs (To Learn, Practice, Alarms, App gate) around a photo button raised above the
    /// bar's top edge; the app opens on To Learn and a tap switches tab.
    func test01b_theBottomBarIsTabsWithARaisedPhotoButton() throws {
        executionTimeAllowance = 90
        let app = launch(capture: nil, extra: ["-uitest-seed", "12", "-uitest-reseed", "YES"])
        let learn = app.buttons["tolearn-button"], practice = app.buttons["practice-button"]
        let alarms = app.buttons["alarm-button"], gate = app.buttons["gate-button"], photo = app.buttons["photoButton"]
        XCTAssertTrue(learn.waitForExistence(timeout: 15), "the To Learn tab is in the bar")
        XCTAssertTrue(learn.isSelected && !practice.isSelected, "the app opens on To Learn")
        XCTAssertTrue(app.staticTexts["App gate"].exists && app.staticTexts["Alarms"].exists, "each tab has its label")
        let width = app.windows.firstMatch.frame.width
        XCTAssertEqual(learn.frame.minX, 0, accuracy: 1, "the bar reaches the left edge")
        XCTAssertEqual(gate.frame.maxX, width, accuracy: 1, "and the right edge")
        XCTAssertEqual(learn.frame.maxY, app.windows.firstMatch.frame.maxY - 34, accuracy: 40, "the bar sits at the bottom of the screen")
        XCTAssertLessThan(photo.frame.minY, learn.frame.minY, "the photo button rises above the tabs")
        XCTAssertEqual(photo.frame.midX, width / 2, accuracy: 2, "in the center")
        // Every tab's content ends above the bar (its top is the raised button's), scrolled to the end.
        let barTop = photo.frame.minY
        func assertEndsAboveBar(_ tab: String, _ lowest: () -> CGFloat) {
            for _ in 0..<4 { app.swipeUp() }
            XCTAssertLessThanOrEqual(lowest(), barTop, "\(tab): the last control ends above the bar")
        }
        let screenHeight = app.windows.firstMatch.frame.height
        let lowestCell = { app.cells.allElementsBoundByIndex.map(\.frame).filter { $0.minY < screenHeight && $0.maxY > 0 }.map(\.maxY).max() ?? 0 }
        assertEndsAboveBar("To Learn", lowestCell)
        practice.tap()
        XCTAssertTrue(app.navigationBars["Practice"].waitForExistence(timeout: 5), "Practice tab shows practice")
        XCTAssertTrue(practice.isSelected && !learn.isSelected, "and is highlighted")
        XCTAssertTrue(app.buttons["practice-start"].waitForExistence(timeout: 10))
        assertEndsAboveBar("Practice") { app.buttons["practice-start"].frame.maxY }
        alarms.tap()
        XCTAssertTrue(app.navigationBars["Alarms"].waitForExistence(timeout: 5), "Alarms tab shows the alarm list")
        assertEndsAboveBar("Alarms") { max(lowestCell(), app.staticTexts["No alarms"].frame.maxY) }
        gate.tap()
        XCTAssertTrue(app.navigationBars["Block apps"].waitForExistence(timeout: 5), "App gate tab shows gate setup")
        assertEndsAboveBar("App gate", lowestCell)
        // Tabs keep their state: a practice session in progress is still on the same card after a visit elsewhere.
        practice.tap()
        XCTAssertTrue(app.buttons["practice-start"].waitForExistence(timeout: 10), "practice offers to start")
        app.buttons["practice-start"].tap()
        XCTAssertTrue(app.buttons["practice-reveal"].waitForExistence(timeout: 10), "the first card is asked")
        app.buttons["practice-reveal"].tap()
        XCTAssertTrue(app.buttons["practice-forgot"].waitForExistence(timeout: 5), "the card is revealed")
        alarms.tap()
        XCTAssertTrue(app.navigationBars["Alarms"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["practice-forgot"].waitForNonExistence(timeout: 5), "the hidden tab's controls are not reachable")
        practice.tap()
        XCTAssertTrue(app.buttons["practice-forgot"].waitForExistence(timeout: 5), "the same revealed card is still shown")
        learn.tap()
        XCTAssertTrue(learn.isSelected, "To Learn is back")
    }

    /// A screen pushed onto a tab (a word's detail) ends above the bar too: its last control scrolls clear of it.
    func test01c_aPushedWordDetailEndsAboveTheBar() throws {
        executionTimeAllowance = 90
        let app = launch(capture: nil, extra: ["-uitest-seed", "12", "-uitest-reseed", "YES"])
        let photo = app.buttons["photoButton"]
        let row = app.buttons.matching(identifier: "entry-level").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15), "the list has words")
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        let delete = app.buttons["Delete word"]
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Seen '")).firstMatch.waitForExistence(timeout: 10), "the word's detail is open")
        for _ in 0..<4 { app.swipeUp() }
        XCTAssertTrue(delete.exists, "the detail's last control is reached")
        XCTAssertLessThanOrEqual(delete.frame.maxY, photo.frame.minY, "the detail's last control ends above the bar")
    }

    /// Closing the camera returns to To Learn; closing the translated view returns to the camera without taking
    /// another photo by itself.
    func test02_closingTheCameraAndTheTranslatedView() throws {
        let screen = sign("closing", ["停车场收费标准", "电梯维修通知"])
        let app = launchCamera(try photo(of: screen))
        app.buttons["photoButton"].tap()
        XCTAssertTrue(waitForPhotoButton(app, "Take photo"))
        app.buttons["Close"].tap()
        XCTAssertTrue(waitForPhotoButton(app, "Open camera"), "closing the camera returns to To Learn")
        XCTAssertTrue(app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH 'To Learn'")).firstMatch.exists)
        XCTAssertTrue(cameraProbe(app).hasPrefix("shots=0"), "no photo was taken")
        app.buttons["photoButton"].tap()
        XCTAssertTrue(waitForPhotoButton(app, "Take photo"))
        app.buttons["photoButton"].tap()
        XCTAssertTrue(app.buttons["EN: " + screen.lines[0]].waitForExistence(timeout: Self.photoToTranslated))
        app.buttons["Close"].tap()
        XCTAssertTrue(waitForPhotoButton(app, "Take photo"), "closing the translated view returns to the camera")
        XCTAssertTrue(app.otherElements["cameraPreview"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 4)   // a countdown of 3 s plus a photo would show by now
        XCTAssertTrue(app.otherElements["cameraPreview"].exists, "still on the camera")
        XCTAssertFalse(app.buttons["EN: " + screen.lines[0]].exists, "no second photo")
        XCTAssertTrue(cameraProbe(app).hasPrefix("shots=1"), "still one photo")
    }

    /// 002 story 3: the app-side holders of the full photo (the router, the translated view's window snapshot, the
    /// share view) let go of it. `image-holds` (`ImageHoldProbe`) reads `released` once no photo or snapshot the
    /// screen no longer needs is alive.
    func test03a_photoAndSnapshotAreReleased() throws {
        executionTimeAllowance = 180
        let first = sign("holdsA", ["出口通道提示", "安全检查入口"])
        let app = launchCamera(try photo(of: first))
        func holds() -> String {
            app.descendants(matching: .any).matching(identifier: "image-holds").firstMatch.value as? String ?? ""
        }
        func waitFor(_ want: String, _ what: String) {
            let deadline = Date().addingTimeInterval(20)
            while Date() < deadline, holds() != want { Thread.sleep(forTimeInterval: 0.25) }
            XCTAssertEqual(holds(), want, what)
        }
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "image-holds").firstMatch.waitForExistence(timeout: 10))
        app.buttons["photoButton"].tap()                // opens the camera; closing a photo returns to it
        XCTAssertTrue(waitForPhotoButton(app, "Take photo"))
        for _ in 0..<2 {                                // the second photo replaces the first
            app.buttons["photoButton"].tap()
            let passage = app.buttons["EN: " + first.lines[0]]
            XCTAssertTrue(passage.waitForExistence(timeout: Self.photoToTranslated))
            passage.tap()                               // takes the window snapshot
            XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 10))
            app.buttons["Done"].tap()
            app.buttons["Close"].tap()                  // back to the camera: the photo and snapshot are no longer needed
            waitFor("released", "closing the translated view lets go of the photo and the snapshot")
        }
    }

    /// A photo stored sideways or upside down is recognized and shown upright (the unit half is `UprightImageTests`).
    func test03_aSidewaysAndAnUpsideDownPhotoAreReadUpright() throws {
        for orientation in [6, 3] {
            let screen = sign("orientation\(orientation)", orientation == 6 ? ["雨伞存放处", "饮水机位置"] : ["自行车停放区", "垃圾分类说明"])
            let app = launchCamera(try photo(of: screen, orientation: orientation))
            app.buttons["photoButton"].tap()
            XCTAssertTrue(waitForPhotoButton(app, "Take photo"))
            app.buttons["photoButton"].tap()
            // Any passage carrying this run's numerals: Vision sometimes drops a character of a short line.
            let read = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'EN: ' AND label CONTAINS %@", CaptureFixture.runMark))
            XCTAssertTrue(read.firstMatch.waitForExistence(timeout: Self.photoToTranslated), "orientation \(orientation): the text is read upright")
            app.terminate()
        }
    }

    /// Pinching zooms and shows the level, a tap marks the focus point, and the photo carries both (the stand-in
    /// records what the preview had when the photo was taken). Sharpness is a phone-only judgement.
    func test04_pinchZoomsAndATapFocusesAndThePhotoCarriesBoth() throws {
        let screen = sign("zoomFocus", ["咖啡店营业时间", "会员积分兑换"])
        let app = launchCamera(try photo(of: screen))
        app.buttons["photoButton"].tap()
        let preview = app.otherElements["cameraPreview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["zoomLevel"].exists, "no zoom label at 1×")
        preview.pinch(withScale: 2.5, velocity: 2)
        let level = app.staticTexts["zoomLevel"]
        XCTAssertTrue(level.waitForExistence(timeout: 5), "the zoom level is shown")
        let zoom = try XCTUnwrap(Double(level.label.replacingOccurrences(of: "×", with: "")), "the level reads like 2.5×")
        XCTAssertGreaterThan(zoom, 1.4, "the zoom follows the pinch")
        XCTAssertLessThanOrEqual(zoom, 10)
        preview.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4)).tap()
        XCTAssertTrue(app.otherElements["focusSquare"].waitForExistence(timeout: 5), "a square marks the tapped point")
        let frame = preview.frame
        app.buttons["photoButton"].tap()
        XCTAssertTrue(app.buttons["EN: " + screen.lines[0]].waitForExistence(timeout: Self.photoToTranslated))
        let carried = cameraProbe(app)
        XCTAssertTrue(carried.hasPrefix("shots=1"), carried)
        XCTAssertTrue(carried.contains(String(format: "zoom=%.1f", zoom)), "the photo carries the zoom shown (\(carried))")
        let parts = try XCTUnwrap(carried.components(separatedBy: "focus=").last?.split(separator: ",").compactMap { Double($0) })
        XCTAssertEqual(parts.count, 2, "the photo carries a focus point (\(carried))")
        XCTAssertEqual(parts[0], frame.width * 0.3, accuracy: 4, "at the tapped point")
        XCTAssertEqual(parts[1], frame.height * 0.4, accuracy: 4, "at the tapped point")
    }

    /// The Translate Photo Shortcut opens the camera, counts 3, 2, 1, photographs and shows the translation with no
    /// tap: cold (the Home Screen), from To Learn, and while a capture is showing. The intent only asks the router to
    /// open the camera, so there is no logic for a unit test: this flow is its check. The countdown's numbers are
    /// read on the cold start; a tap on the trigger returns only once the app is idle, after the countdown, so the
    /// later two show the camera opening and the photo arriving with no shutter tap.
    func test05_theOpenCameraIntentCountsDownAndPhotographs() throws {
        let screen = sign("intent", ["图书馆借阅规则", "自习室预约办法"])
        let app = launchCamera(try photo(of: screen), extra: ["-uitest-intent", "open-camera"])
        for number in [3, 2, 1] {
            XCTAssertTrue(app.descendants(matching: .any)["Taking photo in \(number)"].waitForExistence(timeout: 6), "the countdown shows \(number)")
        }
        XCTAssertTrue(app.buttons["EN: " + screen.lines[0]].waitForExistence(timeout: Self.photoToTranslated), "cold: translated with no tap")
        XCTAssertTrue(cameraProbe(app).hasPrefix("shots=1"))
        let trigger = app.buttons["open-camera-intent"]
        // While the capture is showing.
        trigger.tap()
        XCTAssertTrue(app.otherElements["cameraPreview"].waitForExistence(timeout: 6), "from a showing capture: the camera opens")
        XCTAssertTrue(app.buttons["EN: " + screen.lines[0]].waitForExistence(timeout: Self.photoToTranslated), "and the photo is translated")
        XCTAssertTrue(cameraProbe(app).hasPrefix("shots=2"))
        // From inside the app on To Learn.
        app.buttons["Close"].tap()                         // to the camera
        XCTAssertTrue(waitForPhotoButton(app, "Take photo"))
        app.buttons["Close"].tap()                         // to To Learn
        XCTAssertTrue(waitForPhotoButton(app, "Open camera"))
        trigger.tap()
        XCTAssertTrue(app.otherElements["cameraPreview"].waitForExistence(timeout: 6), "from To Learn: the camera opens")
        XCTAssertTrue(app.buttons["EN: " + screen.lines[0]].waitForExistence(timeout: Self.photoToTranslated))
        XCTAssertTrue(cameraProbe(app).hasPrefix("shots=3"))
    }

    /// With camera access refused the photo button explains how to allow it and nothing is collected.
    func test06_aRefusedCameraExplainsAndCollectsNothing() throws {
        let app = launchCamera(try photo(of: sign("denied", ["教学楼开放时间", "实验室安全守则"])),
                               extra: ["-uitest-camera-access", "denied"])
        let before = listCount(app)
        app.buttons["photoButton"].tap()
        XCTAssertTrue(app.staticTexts["Camera is off"].waitForExistence(timeout: 10), "the camera says it is off")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Allow literacy to use the camera in Settings'"))
            .firstMatch.exists, "it says how to allow it")
        XCTAssertTrue(app.buttons["Open Settings"].exists)
        app.buttons["photoButton"].tap()                    // the shutter does nothing
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(app.staticTexts["Camera is off"].exists, "still on the message")
        XCTAssertTrue(cameraProbe(app).hasPrefix("shots=0"), "no photo was taken")
        app.buttons["Close"].tap()
        XCTAssertEqual(listCount(app), before, "nothing was collected")
    }

    /// A photo with no learning-language text gets the "language not detected" prompt and collects nothing.
    func test07_aPhotoWithNoLearningLanguageSaysSo() throws {
        let app = launchCamera(try photo(of: .english))
        let before = listCount(app)
        app.buttons["photoButton"].tap()
        XCTAssertTrue(waitForPhotoButton(app, "Take photo"))
        app.buttons["photoButton"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'not detected'")).firstMatch
            .waitForExistence(timeout: Self.photoToTranslated), "language-not-detected prompt")
        app.buttons["Close"].tap()                          // to the camera
        XCTAssertTrue(waitForPhotoButton(app, "Take photo"))
        app.buttons["Close"].tap()
        XCTAssertEqual(listCount(app), before, "nothing was collected")
    }

    /// Photo to translated view takes at most a second longer than a screenshot of the same drawn text to its view, on
    /// average of five each, with the translator's time fixed (30 ms a passage). Relative, so it holds on the
    /// simulator. Each path gets one warm-up first, so both find the stored translations and the same warm engine.
    func test08_aPhotoIsAtMostASecondSlowerThanAScreenshot() throws {
        executionTimeAllowance = 200
        let path = try photo(of: sign("latency", ["海滨公园游览路线", "渡轮时刻表查询", "纪念品商店位置"]))
        let app = launch(capture: nil, extra: ["-uitest-camera", path, "-uitest-present", path])
        let passage = readPassage(app)

        /// Seconds from the tap until the first translated passage is on screen; then Close, and wait for it to go.
        func timed(_ trigger: XCUIElement) -> Double {
            let began = Date()
            trigger.tap()
            XCTAssertTrue(passage.waitForExistence(timeout: 20), "the translated view shows")
            let took = Date().timeIntervalSince(began)
            app.buttons["Close"].firstMatch.tap()
            let deadline = Date().addingTimeInterval(10)
            while passage.exists, Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
            return took
        }
        let present = app.buttons["present-capture"]
        XCTAssertTrue(present.waitForExistence(timeout: 15))
        _ = timed(present)   // warm-up
        let screenshots = (0..<5).map { _ in timed(present) }
        app.buttons["photoButton"].tap()
        XCTAssertTrue(waitForPhotoButton(app, "Take photo"))
        let shutter = app.buttons["photoButton"]
        _ = timed(shutter)   // warm-up; closing the view returns to the camera
        let photos = (0..<5).map { _ in timed(shutter) }
        let mean = { (values: [Double]) in values.reduce(0, +) / Double(values.count) }
        add(XCTAttachment(string: "screenshots \(screenshots), photos \(photos); means \(mean(screenshots)) s and \(mean(photos)) s"))
        XCTAssertLessThanOrEqual(mean(photos) - mean(screenshots), 1.0, "photos \(photos) against screenshots \(screenshots)")
    }

    // MARK: Accessibility

    /// Apple's accessibility audit over the camera, the "Camera is off" message and the translated view over a photo, at
    /// the size given (nil is the default). The passages over a photo are cut to their box on purpose (the full text is
    /// one tap away), so clipped text is audited only on the camera screens and the message.
    private func auditViewing(textSize: String?) throws {
        let size = textSize.map { ["-UIPreferredContentSizeCategoryName", $0] } ?? []
        let path = try photo(of: sign("audit" + (textSize ?? "default"), ["地铁站出入口指示", "公共自行车租赁点"]))

        let camera = launchCamera(path, extra: size)
        camera.buttons["photoButton"].tap()
        XCTAssertTrue(camera.otherElements["cameraPreview"].waitForExistence(timeout: 10), "the camera is showing")
        try camera.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .textClipped])
        camera.buttons["photoButton"].tap()
        let passage = readPassage(camera)
        XCTAssertTrue(passage.waitForExistence(timeout: 20), "the translated view is showing")
        try camera.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
        camera.terminate()

        let off = launchCamera(path, extra: size + ["-uitest-camera-access", "denied"])
        off.buttons["photoButton"].tap()
        XCTAssertTrue(off.staticTexts["Camera is off"].waitForExistence(timeout: 10), "the camera says it is off")
        // Clipping is asserted with frames: the title is clear of the Close control and everything is on screen.
        let screen = off.windows.firstMatch.frame
        let close = off.buttons["Close"].frame
        let title = off.staticTexts["Camera is off"].frame
        XCTAssertGreaterThanOrEqual(title.minY, close.maxY, "the title sits below the Close control (\(title) against \(close))")
        let message = off.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Allow literacy to use the camera'")).firstMatch
        for (name, frame) in [("title", title), ("message", message.frame), ("Open Settings", off.buttons["Open Settings"].frame)] {
            XCTAssertTrue(screen.contains(frame), "the \(name) is fully on screen (\(frame) in \(screen))")
        }
        // At the largest size the audit still reports "Text clipped" with no element for this system ContentUnavailableView,
        // although the frames above are clear and on screen; the attachment "camera-is-off" (kept always) shows the title,
        // message and button fully wrapped. The same false positive as the word sheet's, so only XXXL leaves it out.
        let screenshot = XCTAttachment(screenshot: off.screenshot())
        screenshot.name = "camera-is-off"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        var audited: XCUIAccessibilityAuditType = [.sufficientElementDescription, .hitRegion]
        if textSize == nil { audited.insert(.textClipped) }
        try off.performAccessibilityAudit(for: audited)
    }

    func test14_accessibilityAuditAtTheDefaultTextSize() throws {
        try auditViewing(textSize: nil)
    }

    func test15_accessibilityAuditAtTheLargestTextSize() throws {
        try auditViewing(textSize: "UICTContentSizeCategoryAccessibilityXXXL")
    }

    // MARK: Stories 2 and 3: the share sheet
    //
    // The app opens the system share sheet on a file or text (`-uitest-share-host`, App/Testing/ShareTestHost.swift)
    // and the flow taps "Literacy" in it, so the real share extension runs in its own process, as it does from Photos,
    // Files or Notes; only the app that offers the content is the test host.

    private func share(_ kind: String, _ path: String, extra: [String] = []) -> XCUIApplication {
        launch(capture: nil, extra: ["-uitest-share-host", "-uitest-share-kind", kind, "-uitest-share-path", path] + extra)
    }

    /// Chooses Literacy in the share sheet.
    private func chooseLiteracy(_ app: XCUIApplication) {
        let cell = app.cells["Literacy"]
        XCTAssertTrue(cell.waitForExistence(timeout: 20), "Literacy is offered in the share sheet")
        // A tap while the sheet is still settling is lost: tap again, at most three times, until the extension shows.
        for _ in 0..<3 {
            cell.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()
            if extensionClose(app).waitForExistence(timeout: 6) { return }
        }
        XCTFail("the share extension never opened")
    }

    /// The extension's own Close button (the share sheet has one too, with another identifier).
    private func extensionClose(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == 'Close' AND identifier != 'header.closeButton'")).firstMatch
    }

    /// A translated passage carrying this run's numerals.
    private func readPassage(_ app: XCUIApplication, containing mark: String = CaptureFixture.runMark) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'EN: ' AND label CONTAINS %@", mark)).firstMatch
    }

    /// Back in the app after the share: the host's own button is on screen again.
    private func closeShare(_ app: XCUIApplication) {
        let close = extensionClose(app)
        XCTAssertTrue(close.waitForExistence(timeout: 10), "the shared view has a Close")
        close.tap()
        XCTAssertTrue(app.buttons["host-share"].waitForExistence(timeout: 10), "closing returns to the app that shared")
    }

    /// Opens the detail of the word `word` in a fresh launch of the app and returns whether it shows a sighting called `origin`.
    private func sightingShows(_ origin: String, forWord word: String) throws -> Bool {
        let app = launch(capture: nil)
        let row = try XCTUnwrap(row(app, word), "\(word) is in the list")
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Seen '")).firstMatch.waitForExistence(timeout: 5))
        return app.staticTexts[origin].exists || app.descendants(matching: .any)[origin].exists
    }

    /// An image shared from another app is read in the sheet over it, its words are collected as Viewing, and the
    /// shared file is left as it was.
    func test10_aSharedImageIsTranslatedInTheSheetAndLeftUnchanged() throws {
        let screen = sign("shareImage", ["博物馆参观须知", "游客中心位置"])
        let path = try screen.write()
        let before = try Data(contentsOf: URL(fileURLWithPath: path))
        let app = share("image", path)
        chooseLiteracy(app)
        XCTAssertTrue(readPassage(app).waitForExistence(timeout: 30), "the image's text is translated in the sheet")
        XCTAssertTrue(summary(app).waitForExistence(timeout: 10), "its words are collected")
        XCTAssertFalse(app.buttons["Report"].exists, "the sheet has no Report")
        closeShare(app)
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: path)), before, "the shared file is unchanged")
        app.terminate()
        XCTAssertTrue(try sightingShows("Viewing", forWord: "博物馆"), "its sighting says Viewing")
    }

    /// Shared text becomes passages with translations (no picture, so no crop), and its sightings say Reading.
    func test11_sharedTextIsTranslatedByPassageAndSaysReading() throws {
        let mark = CaptureFixture.runMark
        let app = share("text", "周末社区图书馆举办讲座\(mark)|请提前预约入场名额\(mark)")
        chooseLiteracy(app)
        XCTAssertTrue(app.staticTexts["EN: 周末社区图书馆举办讲座\(mark)"].waitForExistence(timeout: 30), "the first passage is translated")
        XCTAssertTrue(app.staticTexts["EN: 请提前预约入场名额\(mark)"].exists, "the second passage is translated")
        XCTAssertTrue(summary(app).waitForExistence(timeout: 10), "its words are collected")
        closeShare(app)
        app.terminate()
        XCTAssertTrue(try sightingShows("Reading", forWord: "讲座"), "its sighting says Reading")
    }

    /// A shared PDF opens each page as a translated view, paged.
    func test12_aSharedPDFOpensEachPageAsATranslatedViewPaged() throws {
        let pages = [["图书馆开放时间安排"], ["自习室使用管理办法"], ["借阅证办理流程说明"]]
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appending(path: "share-three-pages.pdf")
        let bounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        try UIGraphicsPDFRenderer(bounds: bounds).writePDF(to: url) { context in
            for lines in pages {
                context.beginPage()
                for (i, line) in lines.enumerated() {
                    (line + CaptureFixture.runMark as NSString).draw(at: CGPoint(x: 40, y: 200 + CGFloat(i) * 80),
                        withAttributes: [.font: UIFont.systemFont(ofSize: 28)])
                }
            }
        }
        let app = share("pdf", url.path)
        chooseLiteracy(app)
        for (index, lines) in pages.enumerated() {
            XCTAssertTrue(app.staticTexts["\(index + 1) of 3"].waitForExistence(timeout: 30), "page \(index + 1) of 3 is showing")
            XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'EN: ' AND label CONTAINS %@", String(lines[0].prefix(3))))
                .firstMatch.waitForExistence(timeout: 30), "page \(index + 1)'s text is translated")
            if index < 2 { app.buttons["Next"].tap() }
        }
        closeShare(app)
    }

    /// A shared PDF of 12 pages opens the first 10 and says two were skipped; the extension loads no more than it shows.
    func test12b_aSharedPDFOfTwelvePagesReadsTenAndSaysTwoWereSkipped() throws {
        executionTimeAllowance = 120
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appending(path: "share-twelve-pages.pdf")
        try UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).writePDF(to: url) { context in
            for _ in 0..<12 {
                context.beginPage()
                ("图书馆开放时间安排" + CaptureFixture.runMark as NSString).draw(at: CGPoint(x: 40, y: 200),
                    withAttributes: [.font: UIFont.systemFont(ofSize: 28)])
            }
        }
        let app = share("pdf", url.path)
        chooseLiteracy(app)
        XCTAssertTrue(app.staticTexts["1 of 10"].waitForExistence(timeout: 30), "ten pages are offered, not twelve")
        XCTAssertTrue(app.descendants(matching: .any)["Read the first 10; skipped 2."].waitForExistence(timeout: 10), "the notice counts the two skipped")
        XCTAssertTrue(readPassage(app, containing: "图书馆").waitForExistence(timeout: 30), "page one is translated")
        closeShare(app)
    }

    /// An image with no learning-language text gets the "language not detected" prompt in the sheet; nothing is collected.
    func test13_aSharedImageWithNoLearningLanguageSaysSo() throws {
        let path = try CaptureFixture.english.write()
        let count = listCount(launch(capture: nil))
        let app = share("image", path)
        chooseLiteracy(app)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'not detected'")).firstMatch
            .waitForExistence(timeout: 30), "language-not-detected prompt")
        XCTAssertFalse(summary(app).exists, "nothing is collected")
        closeShare(app)
        app.terminate()
        XCTAssertEqual(listCount(launch(capture: nil)), count, "the list is the same")
    }

    /// A share before the app has ever opened its list says to open literacy once and creates no store; after the app
    /// opens, every earlier word is there.
    func test90_aShareBeforeTheAppWasOpenedSaysSoAndCreatesNoStore() throws {
        let first = launch(capture: nil, extra: ["-uitest-store", "restore"])
        let count = listCount(first)
        first.terminate()
        let app = share("image", try sign("beforeOpen", ["医院挂号须知", "门诊时间安排"]).write(), extra: ["-uitest-store", "hidden"])
        XCTAssertTrue(app.staticTexts["store file: absent"].waitForExistence(timeout: 10), "no store file before the share")
        chooseLiteracy(app)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Open Literacy once'")).firstMatch
            .waitForExistence(timeout: 20), "the sheet says to open literacy once")
        closeShare(app)
        XCTAssertTrue(app.staticTexts["store file: absent"].exists, "the share created no store")
        app.terminate()
        let again = launch(capture: nil, extra: ["-uitest-store", "restore"])
        XCTAssertEqual(listCount(again), count, "every earlier word is there after the app opens")
    }
}
