import CoreGraphics

/// Which key a touch is on, and what a set of fingers entered (004-keyboard-translate-and-capture
/// FR-030–FR-032). Pure: the touch surface feeds it the fingers and draws what it reports.
///
/// - The gaps between keys and the margins at the edges belong to the nearest key, so no touch is lost.
/// - A key is pressed when a finger lands on it and entered when the finger lifts, on the key under the
///   finger then, so sliding corrects a miss. Delete and shift act on landing.
/// - Fingers are independent, and their keys are entered in the order the fingers landed, whichever
///   lifts first.
public struct KeyHitTester: Sendable {
    public struct Key: Sendable {
        public let key: KeyboardKey
        public let frame: CGRect

        public init(key: KeyboardKey, frame: CGRect) {
            self.key = key
            self.frame = frame
        }
    }

    public enum Event: Equatable, Sendable {
        /// A finger is on the key: show it pressed.
        case press(touch: Int, key: KeyboardKey)
        /// The finger left the key (lifted, slid off or was cancelled): show it released.
        case release(touch: Int, key: KeyboardKey)
        /// The key is entered.
        case enter(touch: Int, key: KeyboardKey)
    }

    /// How far outside the key area a finger may stray before the touch is cancelled.
    public static let cancelDistance: CGFloat = 24

    private var keys: [Key]
    private var bounds: CGRect
    /// Fingers that are down, with the key each is on (nil once cancelled by sliding off).
    private var fingers: [Int: Finger] = [:]
    /// What the fingers will enter, in landing order; an entry leaves once it is ready and all before it have.
    private var queue: [Entry] = []

    private struct Finger {
        var key: KeyboardKey?
        let actsOnLanding: Bool
    }

    private struct Entry {
        let touch: Int
        var key: KeyboardKey?
        var ready: Bool
    }

    public init(keys: [Key], bounds: CGRect) {
        self.keys = keys
        self.bounds = bounds
    }

    /// New key frames (a page change, a layout change); fingers already down stay down.
    public mutating func update(keys: [Key], bounds: CGRect? = nil) {
        self.keys = keys
        if let bounds { self.bounds = bounds }
    }

    public func isHeld(_ touch: Int) -> Bool { fingers[touch] != nil }

    /// The key at a point inside the key area: the one containing it, else the nearest.
    public func key(at point: CGPoint) -> KeyboardKey? {
        bounds.contains(point) ? nearest(to: point) : nil
    }

    public mutating func began(_ touch: Int, at point: CGPoint) -> [Event] {
        guard fingers[touch] == nil, let key = key(at: point) else { return [] }
        fingers[touch] = Finger(key: key, actsOnLanding: key.actsOnLanding)
        queue.append(Entry(touch: touch, key: key, ready: key.actsOnLanding))
        return [.press(touch: touch, key: key)] + flush()
    }

    public mutating func moved(_ touch: Int, to point: CGPoint) -> [Event] {
        guard var finger = fingers[touch], let current = finger.key, !finger.actsOnLanding else { return [] }
        let next = bounds.insetBy(dx: -Self.cancelDistance, dy: -Self.cancelDistance).contains(point)
            ? nearest(to: point) : nil
        guard next != current else { return [] }
        finger.key = next
        fingers[touch] = finger
        setEntry(of: touch, key: next, ready: next == nil)
        guard let next else { return [.release(touch: touch, key: current)] + flush() }
        return [.release(touch: touch, key: current), .press(touch: touch, key: next)]
    }

    /// The finger lifted at `point`: the key under it is entered.
    public mutating func ended(_ touch: Int, at point: CGPoint) -> [Event] {
        guard let finger = fingers[touch] else { return [] }
        let slid = moved(touch, to: point)
        let key = fingers[touch]?.key
        fingers[touch] = nil
        guard let key else { return slid }
        if !finger.actsOnLanding { setEntry(of: touch, key: key, ready: true) }
        return slid + [.release(touch: touch, key: key)] + flush()
    }

    public mutating func cancelled(_ touch: Int) -> [Event] {
        guard let finger = fingers.removeValue(forKey: touch) else { return [] }
        guard let key = finger.key else { return flush() }
        if !finger.actsOnLanding { setEntry(of: touch, key: nil, ready: true) }
        return [.release(touch: touch, key: key)] + flush()
    }

    private mutating func setEntry(of touch: Int, key: KeyboardKey?, ready: Bool) {
        guard let index = queue.firstIndex(where: { $0.touch == touch }) else { return }
        queue[index].key = key
        queue[index].ready = ready
    }

    private mutating func flush() -> [Event] {
        var events: [Event] = []
        while let first = queue.first, first.ready {
            queue.removeFirst()
            if let key = first.key { events.append(.enter(touch: first.touch, key: key)) }
        }
        return events
    }

    private func nearest(to point: CGPoint) -> KeyboardKey? {
        keys.min { Self.distance(from: point, to: $0.frame) < Self.distance(from: point, to: $1.frame) }?.key
    }

    /// Squared distance to the rectangle (0 inside); the nearer centre decides a tie.
    private static func distance(from point: CGPoint, to frame: CGRect) -> CGFloat {
        let dx = max(frame.minX - point.x, 0, point.x - frame.maxX)
        let dy = max(frame.minY - point.y, 0, point.y - frame.maxY)
        let cx = point.x - frame.midX, cy = point.y - frame.midY
        return (dx * dx + dy * dy) + (cx * cx + cy * cy) * 1e-6
    }
}
