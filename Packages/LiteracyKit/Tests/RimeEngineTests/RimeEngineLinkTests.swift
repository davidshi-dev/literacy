import Testing
@testable import RimeEngine

@Suite struct RimeEngineLinkTests {
    @Test func linkedLibrimeReportsItsVersion() {
        #expect(RimeEngine.version.hasPrefix("1.17"))
    }
}
