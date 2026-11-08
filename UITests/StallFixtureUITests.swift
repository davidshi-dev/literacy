import XCTest

/// Not a flow: draws the 70-passage screen of `CaptureScaleFlowsUITests/test04` to the path in `STALL_FIXTURE_PATH`
/// (passed to xcodebuild as `TEST_RUNNER_STALL_FIXTURE_PATH`), so `tools/test.sh`'s stall check can open the same
/// image in the app launched without XCUITest. `tools/test.sh sim` never runs it by itself.
final class StallFixtureUITests: XCTestCase {
    func testDrawsTheSeventyPassageScreen() throws {
        executionTimeAllowance = 60
        let target = try XCTUnwrap(ProcessInfo.processInfo.environment["STALL_FIXTURE_PATH"], "STALL_FIXTURE_PATH is not set")
        let drawn = URL(fileURLWithPath: try CaptureFixture.seventy.write())
        try? FileManager.default.removeItem(atPath: target)
        try FileManager.default.copyItem(at: drawn, to: URL(fileURLWithPath: target))
    }
}
