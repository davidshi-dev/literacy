import UIKit
import XCTest

/// 002-viewing-capture: photographing text with the in-app camera. The camera is the stand-in
/// `-uitest-camera <photo>` (`App/Testing/UITestProfile.swift`), which hands over a drawn sign where
/// `AVCaptureSession` would deliver a photo; everything else (the bar, the countdown, zoom, focus, recognition,
/// translation, collection, the lists) is the real app. Each test uses text no other test has, so none depends on
/// what an earlier one left in the list.
@MainActor
final class ViewingFlowsUITests: CaptureFlowTestCase {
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
        XCTAssertTrue(app.buttons["EN: " + screen.lines[0]].waitForExistence(timeout: 20), "the photo's text is translated over it")
        XCTAssertTrue(summary(app).waitForExistence(timeout: 10), "its words are collected")
        XCTAssertTrue(cameraProbe(app).hasPrefix("shots=1"), "one photo was taken")
        app.buttons["Close"].tap()                     // back to the camera
        XCTAssertTrue(waitForPhotoButton(app, "Take photo"))
        app.buttons["Close"].tap()                     // out of the camera
        XCTAssertGreaterThanOrEqual(listCount(app), before, "the list did not shrink")   // reruns find the words already there
        XCTAssertNotNil(row(app, "出口"), "a word from the photo is listed")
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
        XCTAssertTrue(app.buttons["EN: " + screen.lines[0]].waitForExistence(timeout: 20))
        app.buttons["Close"].tap()
        XCTAssertTrue(waitForPhotoButton(app, "Take photo"), "closing the translated view returns to the camera")
        XCTAssertTrue(app.otherElements["cameraPreview"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 4)   // a countdown of 3 s plus a photo would show by now
        XCTAssertTrue(app.otherElements["cameraPreview"].exists, "still on the camera")
        XCTAssertFalse(app.buttons["EN: " + screen.lines[0]].exists, "no second photo")
        XCTAssertTrue(cameraProbe(app).hasPrefix("shots=1"), "still one photo")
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
            XCTAssertTrue(read.firstMatch.waitForExistence(timeout: 20), "orientation \(orientation): the text is read upright")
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
        XCTAssertTrue(app.buttons["EN: " + screen.lines[0]].waitForExistence(timeout: 20))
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
        XCTAssertTrue(app.buttons["EN: " + screen.lines[0]].waitForExistence(timeout: 20), "cold: translated with no tap")
        XCTAssertTrue(cameraProbe(app).hasPrefix("shots=1"))
        let trigger = app.buttons["open-camera-intent"]
        // While the capture is showing.
        trigger.tap()
        XCTAssertTrue(app.otherElements["cameraPreview"].waitForExistence(timeout: 6), "from a showing capture: the camera opens")
        XCTAssertTrue(app.buttons["EN: " + screen.lines[0]].waitForExistence(timeout: 20), "and the photo is translated")
        XCTAssertTrue(cameraProbe(app).hasPrefix("shots=2"))
        // From inside the app on To Learn.
        app.buttons["Close"].tap()                         // to the camera
        XCTAssertTrue(waitForPhotoButton(app, "Take photo"))
        app.buttons["Close"].tap()                         // to To Learn
        XCTAssertTrue(waitForPhotoButton(app, "Open camera"))
        trigger.tap()
        XCTAssertTrue(app.otherElements["cameraPreview"].waitForExistence(timeout: 6), "from To Learn: the camera opens")
        XCTAssertTrue(app.buttons["EN: " + screen.lines[0]].waitForExistence(timeout: 20))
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
            .waitForExistence(timeout: 20), "language-not-detected prompt")
        app.buttons["Close"].tap()                          // to the camera
        XCTAssertTrue(waitForPhotoButton(app, "Take photo"))
        app.buttons["Close"].tap()
        XCTAssertEqual(listCount(app), before, "nothing was collected")
    }
}
