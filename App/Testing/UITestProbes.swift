#if DEBUG
import CoreGraphics
import Dispatch
import LiteracyKit
import os
import Observation
import SwiftData
import SwiftUI

/// Numbers a UI flow reads off the running app (launch with `-uitest-probes`):
///
/// - `stall-meter` (value `max=<ms>`): the longest the main thread was unavailable, so a flow can assert "no stall
///   over 100 ms". A background timer asks the main queue to answer every 10 ms; the longest wait for an answer is
///   the longest stall.
/// - `engine-passages` (value `<n>`): how many passages the stand-in translator has been asked for since launch.
/// - `speech-requests` (value `<language>:<text>` for each request, joined by `|`; `-` when none): what the stand-in
///   synthesizer was asked to say since launch. `speech-asked-at` is `ProcessInfo.systemUptime` of the latest request
///   `voice-lookups` (value `<n>`) how many times it was asked whether a voice is installed, and `speech-active`
///   (value `1` or `0`) whether it is speaking now.
/// - `camera-photo` (value `shots=<n> zoom=<x.x> focus=<x,y|none>`): how many photos the stand-in camera
///   (`-uitest-camera`) has taken and the zoom and focus point the last carried.
/// - `image-holds` (value `released` or `held`): whether a full photo or window snapshot the screen no longer
///   needs is still in memory (`ImageHoldProbe`).
/// - `delivery` (value `recorded=<n> unsent=<n> duplicates=<n> han=<n> reports=<n> reportParts=<names>
///   feedbackImages=<n>`): what the stand-in server
///   (`-uitest-server recording`) has been sent and what telemetry is still waiting, scanned twice a second off the
///   main thread. `han` counts recorded requests holding a Han character in telemetry (captured text must never be
///   sent); `reports` counts recorded report requests, `reportParts` names their parts (the last one's), and
///   `feedbackImages` counts report images still on the phone. `usage=<name>:<n>,...` (`-` when none) counts the
///   recorded usage events by name (Story 7), which is how a flow reads "exactly one event of that name".
/// - `sighting-origins` (value `<text>=<origin>` for each stored sighting, joined by `|`; `-` when none): the origin
///   each sighting was stored with, since the detail no longer shows it. Read off the main actor twice a second.
/// Weak references to every image `CaptureRouter.present` decoded and every window snapshot a passage tap took
/// (002-viewing-capture, story 3). `value` is `held` while an image the screen no longer needs is alive: while a
/// capture is showing, its own newest photo and snapshot are expected to be alive, so only older ones count; with
/// none showing, any alive one counts.
@MainActor
final class ImageHoldProbe {
    static let shared = ImageHoldProbe()
    private var photos: [WeakImage] = []
    private var snapshots: [WeakImage] = []
    private struct WeakImage { weak var image: CGImage? }

    func noteDecoded(_ image: CGImage) { photos.append(WeakImage(image: image)) }
    func noteSnapshot(_ image: CGImage) { snapshots.append(WeakImage(image: image)) }

    var value: String {
        var showing = false
        if case .showing = CaptureRouter.shared.state { showing = true }
        let alive = [photos, snapshots].map { list in
            list.dropLast(showing ? 1 : 0).contains { $0.image != nil }
        }
        return alive.contains(true) ? "held" : "released"
    }
}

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
        if ms > 50 { DebugMode.stallLog.notice("stall \(ms) ms") }
    }
    func reset() {
        if DebugMode.logsStalls { DebugMode.stallLog.notice("stall meter reset, was \(self.maxMs) ms") }
        maxMs = 0
    }
}

/// The delivery probe's numbers, read from the stand-in server's folder and the telemetry stores.
final class DeliveryProbe: @unchecked Sendable {
    static let shared = DeliveryProbe()
    private let state = OSAllocatedUnfairLock(initialState: "")
    private var timer: DispatchSourceTimer?
    private let queue = DispatchQueue(label: "delivery-probe", qos: .utility)

    var value: String { state.withLock { $0 } }

    func start() {
        guard timer == nil else { return }
        let source = DispatchSource.makeTimerSource(queue: queue)
        source.schedule(deadline: .now(), repeating: .milliseconds(500))
        source.setEventHandler { [state] in
            let scanned = Self.scan()
            state.withLock { $0 = scanned }
        }
        source.resume()
        timer = source
    }

    static func scan() -> String {
        var ids: [String] = []
        var han = 0
        var reports = 0
        var reportParts: [String] = []
        var usage: [String: Int] = [:]
        let folder = URL.documentsDirectory.appending(path: "UITestServer")
        for url in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        where url.pathExtension == "json" {
            guard let data = try? Data(contentsOf: url) else { continue }
            guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let body = object["body"] as? [String: Any] else { continue }
            if body["report"] != nil {
                reports += 1
                reportParts = (body["parts"] as? [String]) ?? []
                continue
            }
            if let text = String(data: data, encoding: .utf8),
               text.unicodeScalars.contains(where: { (0x4E00...0x9FFF).contains($0.value) }) { han += 1 }
            if let entries = body["entries"] as? [[String: Any]] {
                ids += entries.compactMap { $0["id"] as? String }
                for case let name? in entries.filter({ $0["kind"] as? String == "usage" })
                    .map({ ($0["body"] as? [String: Any])?["name"] as? String }) { usage[name, default: 0] += 1 }
            }
        }
        let unsent = [TelemetryStore.app, TelemetryStore.group].reduce(0) { $0 + $1.unsent(limit: .max).count }
        let images = ((try? FileManager.default.contentsOfDirectory(
            at: FeedbackStore.group.folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "png" }.count
        return "recorded=\(ids.count) unsent=\(unsent) duplicates=\(ids.count - Set(ids).count) han=\(han) "
            + "reports=\(reports) reportParts=\(reportParts.sorted().joined(separator: ",")) feedbackImages=\(images) "
            + "usage=\(usage.isEmpty ? "-" : usage.sorted { $0.key < $1.key }.map { "\($0.key):\($0.value)" }.joined(separator: ","))"
    }
}

/// One-point elements top left: the longest stall since the last reset, its reset button, the engine count and the
/// delivery numbers.
struct StallMeterView: View {
    var meter = StallMeter.shared
    let container: ModelContainer
    @State private var origins = "-"

    private static var cameraValue: String {
        let last = CameraRecorder.shots.last
        let focus = last?.focus.map { String(format: "%.2f,%.2f", $0.x, $0.y) }
        return "shots=\(CameraRecorder.shots.count) zoom=\(String(format: "%.1f", Double(last?.zoom ?? 0))) focus=\(focus ?? "none")"
    }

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
            TimelineView(.periodic(from: .now, by: 0.1)) { _ in
                Text("·").font(.system(size: 1))
                    .accessibilityIdentifier("camera-photo")
                    .accessibilityValue(Self.cameraValue)
            }
            TimelineView(.periodic(from: .now, by: 0.2)) { _ in
                Text("·").font(.system(size: 1))
                    .accessibilityIdentifier("image-holds")
                    .accessibilityValue(ImageHoldProbe.shared.value)
            }
            TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                Text("·").font(.system(size: 1))
                    .accessibilityIdentifier("delivery")
                    .accessibilityValue(DeliveryProbe.shared.value)
            }
            Text("·").font(.system(size: 1))
                .accessibilityIdentifier("sighting-origins")
                .accessibilityValue(origins)
                .task {
                    let container = container
                    for _ in 0..<600 {   // bounded: five minutes
                        origins = await Task.detached {
                            let all = (try? ModelContext(container).fetch(FetchDescriptor<Occasion>())) ?? []
                            return all.isEmpty ? "-" : all.map { "\($0.text)=\($0.origin.rawValue)" }.joined(separator: "|")
                        }.value
                        try? await Task.sleep(for: .milliseconds(500))
                    }
                }
            Text("·").font(.system(size: 1))
                .accessibilityIdentifier("stall-meter")
                .accessibilityValue("max=\(meter.maxMs)")
        }
        .onAppear {
            meter.start()
            DeliveryProbe.shared.start()
        }
    }
}
#endif

#if DEBUG
/// Buttons a flow taps to start a capture from inside the running app, bottom left, clear of the navigation bar that
/// covers the top:
/// - `open-camera-intent` (`-uitest-intent open-camera`): runs the Open Camera intent's `perform`.
/// - `present-capture` (`-uitest-present <path>`): shows the image at `<path>` as a screenshot capture would be shown
///   (`CaptureRouter.present(imageData:)`, which the Shortcut ends in), so a flow can time it from a tap.
/// - `open-from-card` (`-uitest-card-open <path>`): shows the image on the card's capture, then does what the card's
///   "Open in literacy" ends in (`CaptureRouter.showFromCard`), since the system's card does not run on the simulator.
struct DebugTriggers: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if UITestProfile.opensTheCameraThroughTheIntent {
                Button { Task { _ = try? await OpenCameraIntent().perform() } } label: { Self.target }
                    .accessibilityIdentifier("open-camera-intent")
            }
            if let path = UITestProfile.presentPath {
                Button {
                    if let data = FileManager.default.contents(atPath: path) { CaptureRouter.shared.present(imageData: data) }
                } label: { Self.target }
                    .accessibilityIdentifier("present-capture")
            }
            if let path = UITestProfile.cardOpenPath {
                Button {
                    guard let data = FileManager.default.contents(atPath: path), let image = UprightImage.make(from: data) else { return }
                    Task {
                        let id = await CaptureCard.shared.show(AppServices.shared.captureSession(for: image), receivedAt: .now)
                        if let session = CaptureCard.shared.openable(id) { CaptureRouter.shared.showFromCard(session) }
                    }
                } label: { Self.target }
                    .accessibilityIdentifier("open-from-card")
            }
        }
    }

    private static var target: some View {
        Text("·").font(.system(size: 1)).frame(width: 40, height: 40).contentShape(Rectangle())
    }
}
#endif
