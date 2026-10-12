import Testing
@testable import LiteracyKit

/// 002-viewing-capture FR-001: sightings show as Reading, Writing or Viewing.
struct CaptureOriginTests {
    @Test func titlesFollowTheChannelNames() {
        #expect(CaptureOrigin.screenshot.title == "Reading")
        #expect(CaptureOrigin.keyboard.title == "Writing")
        #expect(CaptureOrigin.viewing.title == "Viewing")
    }

    @Test func storedValuesAreUnchanged() {
        #expect(CaptureOrigin.screenshot.rawValue == "screenshot")
        #expect(CaptureOrigin.keyboard.rawValue == "keyboard")
        #expect(CaptureOrigin.viewing.rawValue == "viewing")
    }
}
