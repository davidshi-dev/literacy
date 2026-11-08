import Foundation
#if DEBUG
import os
#endif

/// More → Debug mode: shows each capture's timing line and the translation benchmark. Off by
/// default, in every build configuration.
enum DebugMode {
    static let key = "debugMode"

    #if DEBUG
    /// The log `tools/test.sh`'s stall check reads on the app launched without XCUITest (docs/testing.md, "Stall check"):
    /// the stall meter writes a line for every stall over 50 ms and for its restart, the capture screen its figures.
    static let stallLog = Logger(subsystem: "com.davidshi.literacy", category: "stall")
    /// Only a launch with `-uitest-probes` (the stall meter's) writes the capture and search lines to it.
    static let logsStalls = ProcessInfo.processInfo.arguments.contains("-uitest-probes")
    #endif
}
