#if DEBUG
import Dispatch
import os
import Observation
import SwiftUI

/// Numbers a UI flow reads off the running app (launch with `-uitest-probes`):
///
/// - `stall-meter` (value `max=<ms>`): the longest the main thread was unavailable, so a flow can assert "no stall
///   over 100 ms". A background timer asks the main queue to answer every 10 ms; the longest wait for an answer is
///   the longest stall. The button `stall-reset` clears it just before the action being measured.
/// - `engine-passages` (value `<n>`): how many passages the stand-in translator has been asked for since launch.
/// - `speech-requests` (value `<language>:<text>` for each request, joined by `|`; `-` when none): what the stand-in
///   synthesizer was asked to say since launch. `speech-asked-at` is `ProcessInfo.systemUptime` of the latest request
///   `voice-lookups` (value `<n>`) how many times it was asked whether a voice is installed, and `speech-active`
///   (value `1` or `0`) whether it is speaking now.
@MainActor @Observable
final class StallMeter {
    static let shared = StallMeter()
    static let launchArgument = "-uitest-probes"

    private(set) var maxMs = 0
    @ObservationIgnored private var timer: DispatchSourceTimer?

    func start() {
        guard timer == nil else { return }
        timer = Self.makeTimer { [weak self] asked in
            Task { @MainActor in
                let waited = Int((DispatchTime.now().uptimeNanoseconds - asked) / 1_000_000)
                self?.record(waited)
            }
        }
    }

    /// Built outside the main actor, so its handler may run on its own queue. It reports when each question was
    /// asked; the answer is the time the main actor took to run the report.
    private nonisolated static func makeTimer(_ ask: @escaping @Sendable (UInt64) -> Void) -> DispatchSourceTimer {
        let source = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "stall-meter", qos: .userInteractive))
        source.schedule(deadline: .now(), repeating: .milliseconds(10))
        source.setEventHandler { ask(DispatchTime.now().uptimeNanoseconds) }
        source.resume()
        return source
    }

    private func record(_ ms: Int) {
        maxMs = max(maxMs, ms)
        if ms > 50 { Logger(subsystem: "com.davidshi.literacy", category: "stall").notice("stall \(ms) ms") }
    }
    func reset() { maxMs = 0 }
}

/// One-point elements top left: the longest stall since the last reset, its reset button and the engine count.
struct StallMeterView: View {
    var meter = StallMeter.shared

    var body: some View {
        HStack(spacing: 0) {
            TimelineView(.periodic(from: .now, by: 0.1)) { _ in
                Text("·").font(.system(size: 1))
                    .accessibilityIdentifier("engine-passages")
                    .accessibilityValue("\(FakeTranslator.passagesRequested.withLock { $0 })")
                Text("·").font(.system(size: 1))
                    .accessibilityIdentifier("speech-requests")
                    .accessibilityValue(SpeechRecorder.requests.isEmpty ? "-"
                        : SpeechRecorder.requests.map { "\($0.language):\($0.text)" }.joined(separator: "|"))
                Text("·").font(.system(size: 1))
                    .accessibilityIdentifier("speech-asked-at")
                    .accessibilityValue("\(SpeechRecorder.lastRequestUptime)")
                Text("·").font(.system(size: 1))
                    .accessibilityIdentifier("voice-lookups")
                    .accessibilityValue("\(SpeechRecorder.voiceLookups)")
                Text("·").font(.system(size: 1))
                    .accessibilityIdentifier("speech-active")
                    .accessibilityValue(SpeechRecorder.isSpeaking ? "1" : "0")
            }
            Text("·").font(.system(size: 1))
                .accessibilityIdentifier("stall-meter")
                .accessibilityValue("max=\(meter.maxMs)")
            Button("·") { meter.reset() }.font(.system(size: 1))
                .accessibilityIdentifier("stall-reset")
        }
        .onAppear { meter.start() }
    }
}
#endif
