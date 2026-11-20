import Foundation
#if DEBUG
import os
#endif

/// More → Debug mode: shows each capture's timing line and the translation benchmark. Off by default in every build.
enum DebugMode {
    static let key = "debugMode"

    #if DEBUG
    /// The log that the stall check of `tools/test.sh` reads (docs/testing.md, "Stall check"). The stall meter writes
    /// a line for each stall over 50 ms and for its restart. The capture screen writes its figures.
    static let stallLog = Logger(subsystem: "com.davidshi.literacy", category: "stall")
    /// Only a launch with `-uitest-probes` writes the capture lines.
    static let logsStalls = ProcessInfo.processInfo.arguments.contains("-uitest-probes")
    #endif
}
