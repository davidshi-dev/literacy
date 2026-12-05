#if DEBUG
import Foundation
import os

/// The log that the stall check of `tools/test.sh` reads (docs/testing.md, "Stall check"). The stall meter writes
/// a line for each stall over 50 ms and for its restart. The capture screen writes its figures.
enum StallLog {
    static let log = Logger(subsystem: "com.davidshi.literacy", category: "stall")
    static let launchArgument = "-uitest-probes"
    /// Only a launch with `-uitest-probes` writes the capture lines.
    static let logsStalls = ProcessInfo.processInfo.arguments.contains(launchArgument)
}
#endif
