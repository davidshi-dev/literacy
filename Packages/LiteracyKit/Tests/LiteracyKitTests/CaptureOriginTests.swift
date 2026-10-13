import Testing
@testable import LiteracyKit

/// Sightings show as Reading, Writing or Viewing.
struct CaptureOriginTests {
    @Test func storedValuesAreUnchanged() {
        #expect(CaptureOrigin.screenshot.rawValue == "screenshot")
        #expect(CaptureOrigin.keyboard.rawValue == "keyboard")
        #expect(CaptureOrigin.viewing.rawValue == "viewing")
    }
}
