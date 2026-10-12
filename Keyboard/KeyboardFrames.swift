import KeyboardCommon
import LiteracyKit
import os
import QuartzCore

/// Signposted intervals that end on a screen frame (SC-012, SC-014): the work is done when the next
/// frame is shown, which a display link marks.
@MainActor
enum KeyboardFrames {
    private static var appear: OSSignpostIntervalState?

    static func appearing() {
        appear = KeyboardSignposts.signposter.beginInterval("AppearToTouchable")
    }

    /// The keys are on screen: ends `AppearToTouchable`, once per appearance.
    static func keysShown() {
        guard let state = appear else { return }
        appear = nil
        endAtNextFrame { KeyboardSignposts.signposter.endInterval("AppearToTouchable", state) }
    }

    /// Starts `TouchToRedraw`; it ends at the next frame.
    static func touchLanded() {
        let state = KeyboardSignposts.signposter.beginInterval("TouchToRedraw")
        endAtNextFrame { KeyboardSignposts.signposter.endInterval("TouchToRedraw", state) }
    }

    private static func endAtNextFrame(_ end: @escaping @MainActor () -> Void) {
        FrameTick(end).start()
    }
}

@MainActor
private final class FrameTick: NSObject {
    private let end: @MainActor () -> Void
    private var link: CADisplayLink?
    private var keepAlive: FrameTick?

    init(_ end: @escaping @MainActor () -> Void) { self.end = end }

    func start() {
        keepAlive = self
        link = CADisplayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
    }

    @objc private func tick() {
        link?.invalidate()
        link = nil
        end()
        keepAlive = nil
    }
}
