import KeyboardCommon
import LiteracyKit
import SwiftUI
import UIKit

/// The one touch surface over the key grid (004-keyboard-translate-and-capture FR-030–FR-032): UIKit
/// touches go straight to `KeyboardInput`, so every finger lands without waiting on SwiftUI's gesture
/// system, and the grid underneath only draws. Its frame is the grid's, so a touch's position is in
/// the same space as the key frames.
struct KeyTouchSurface: UIViewRepresentable {
    let input: KeyboardInput
    let frames: [KeyboardKey: CGRect]
    let size: CGSize

    func makeUIView(context: Context) -> SurfaceView { SurfaceView(input: input) }

    func updateUIView(_ view: SurfaceView, context: Context) {
        guard view.frames != frames || view.size != size else { return }
        view.frames = frames
        view.size = size
        input.update(frames: frames, bounds: CGRect(origin: .zero, size: size))
    }

    final class SurfaceView: UIView {
        fileprivate var frames: [KeyboardKey: CGRect] = [:]
        fileprivate var size = CGSize.zero
        private let input: KeyboardInput
        /// A small id for each finger on the glass, for `KeyboardInput`.
        private var ids: [ObjectIdentifier: Int] = [:]
        private var nextID = 0

        init(input: KeyboardInput) {
            self.input = input
            super.init(frame: .zero)
            isMultipleTouchEnabled = true
            backgroundColor = .clear
        }

        required init?(coder: NSCoder) { fatalError("not from a nib") }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            // Fingers that land in the same event are entered in the order they landed.
            for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
                KeyboardFrames.touchLanded()
                ids[ObjectIdentifier(touch)] = nextID
                input.touchBegan(nextID, at: touch.location(in: self))
                nextID += 1
            }
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
                if let id = ids[ObjectIdentifier(touch)] { input.touchMoved(id, to: touch.location(in: self)) }
            }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
                if let id = ids.removeValue(forKey: ObjectIdentifier(touch)) {
                    input.touchEnded(id, at: touch.location(in: self))
                }
            }
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            for touch in touches {
                if let id = ids.removeValue(forKey: ObjectIdentifier(touch)) { input.touchCancelled(id) }
            }
        }
    }
}
