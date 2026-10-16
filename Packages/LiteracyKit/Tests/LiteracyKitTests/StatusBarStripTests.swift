import CoreGraphics
import Foundation
import Testing
@testable import LiteracyKit

/// 008-recognition-quality Story 1: text in the status-bar strip is ignored.
struct StatusBarStripTests {
    /// Sizes of an iPhone 17 Pro and Pro Max screenshot, in pixels.
    static let sizes = [CGSize(width: 1206, height: 2622), CGSize(width: 1320, height: 2868)]

    func passage(_ text: String, y: Double, height: Double = 0.012) -> Passage {
        Passage(text: text, boundingBox: CGRect(x: 0.1, y: y - height / 2, width: 0.3, height: height))
    }

    func run(_ passages: [Passage], size: CGSize, ignoringStatusBar: Bool = true) async throws -> (shown: [Passage], recorder: Recorder) {
        let recorder = Recorder()
        let image = TextImage.render([], size: CGSize(width: size.width / 10, height: size.height / 10))
        let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: passages), translator: FakeTranslator(status: .installed))
        var last: [Passage] = []
        for try await state in pipeline.updates(on: image, ignoringStatusBar: ignoringStatusBar, onStep: recorder.add, onError: recorder.add) {
            if case .ready(let shown, _) = state { last = shown }
        }
        return (last, recorder)
    }

    @Test(arguments: sizes) func dropsTheClockAndABannerAndKeepsTextBelow(size: CGSize) async throws {
        let clock = passage("九点三十", y: 0.02)
        let banner = passage("检测到轻点背面", y: 0.035)
        let below = passage("你好", y: 0.09)
        let (shown, recorder) = try await run([clock, banner, below], size: size)
        #expect(shown.map(\.text) == ["你好"])
        #expect(shown.allSatisfy { $0.translation != nil })
        #expect(recorder.step(.recognize)?.done == 1)
        #expect(recorder.step(.recognize)?.note == "statusBar 2")
    }

    @Test func aPassageStraddlingTheEdgeGoesByItsCentre() async throws {
        let edge = StatusBarStrip.heightFraction
        let mostlyAbove = passage("上面", y: edge - 0.002, height: 0.02)
        let mostlyBelow = passage("下面", y: edge + 0.002, height: 0.02)
        let (shown, _) = try await run([mostlyAbove, mostlyBelow], size: Self.sizes[0])
        #expect(shown.map(\.text) == ["下面"])
    }

    @Test func landscapeHasNoStripSoNothingIsDropped() async throws {
        let top = passage("你好", y: 0.02)
        let (shown, recorder) = try await run([top], size: CGSize(width: 2622, height: 1206))
        #expect(shown.map(\.text) == ["你好"])
        #expect(recorder.step(.recognize)?.note == nil)
    }

    @Test func aScreenWithOnlyStatusBarTextHasNoLearnableText() async throws {
        let (shown, recorder) = try await run([passage("九点", y: 0.02)], size: Self.sizes[1])
        #expect(shown.isEmpty)
        #expect(recorder.step(.recognize)?.done == 0)
    }

    @Test func aPictureNotAskedToIgnoreTheStripKeepsItsTopText() async throws {
        let (shown, recorder) = try await run([passage("九点三十", y: 0.02), passage("你好", y: 0.09)],
                                              size: Self.sizes[0], ignoringStatusBar: false)
        #expect(shown.map(\.text) == ["九点三十", "你好"])
        #expect(recorder.step(.recognize)?.note == nil)
    }

    /// Story 1: only literacy's own screenshots are filtered; the card path and the overlay both create a `.screenshot` session.
    @MainActor @Test(arguments: [(CaptureOrigin.screenshot, ["你好"]), (.viewing, ["九点三十", "你好"])])
    func theSessionFiltersOnlyScreenshots(origin: CaptureOrigin, expected: [String]) async throws {
        let capture = try CaptureSessionTests().session([passage("九点三十", y: 0.02), passage("你好", y: 0.09)], origin: origin)
        await capture.run(mode: "overlay", startup: .zero)
        guard case .ready(let shown, _) = capture.state else { Issue.record("state \(capture.state)"); return }
        #expect(shown.map(\.text) == expected)
    }

    @Test func filtering200PassagesIsFast() {
        let strip = StatusBarStrip(imageSize: Self.sizes[0])
        let many = (0..<200).map { passage("你好", y: Double($0) / 200) }
        let clock = ContinuousClock()
        let took = clock.measure { _ = strip.removing(from: many) }
        #expect(took < .milliseconds(50))
    }
}
