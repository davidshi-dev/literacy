import LiteracyKit
import SwiftUI
import UIKit

/// The system-facing half of the keyboard: hosts the SwiftUI view and writes edits to the host
/// field. Everything else is `KeyboardSession` (004-keyboard-translate-and-capture).
final class KeyboardViewController: UIInputViewController {
    private var hosting: UIHostingController<KeyboardView>?

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        KeyboardFrames.appearing()
        let defaults = hasFullAccess ? AppGroup.defaults : .standard
        show(KeyboardServices.makeSession(hasFullAccess: hasFullAccess),
             feedback: KeyFeedback(haptics: KeyboardSettingsStore(defaults: defaults).haptics))
    }

    private func show(_ session: KeyboardSession, feedback: KeyFeedback) {
        hosting?.willMove(toParent: nil)
        hosting?.view.removeFromSuperview()
        hosting?.removeFromParent()

        let apply: (KeyboardSession.HostEdit) -> Void = { [weak self] in self?.apply($0) }
        let input = KeyboardInput(session: session, apply: apply,
                                  nextKeyboard: { [weak self] in self?.advanceToNextInputMode() })
        input.showsNextKeyboardKey = needsInputModeSwitchKey
        input.reset(for: Self.capitalization(textDocumentProxy.autocapitalizationType))
        let view = KeyboardView(session: session, input: input, feedback: feedback, apply: apply)
        let controller = UIHostingController(rootView: view)
        controller.view.backgroundColor = .clear
        controller.view.translatesAutoresizingMaskIntoConstraints = false
        addChild(controller)
        self.view.addSubview(controller.view)
        NSLayoutConstraint.activate([
            controller.view.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
            controller.view.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
            controller.view.topAnchor.constraint(equalTo: self.view.topAnchor),
            controller.view.bottomAnchor.constraint(equalTo: self.view.bottomAnchor),
        ])
        let height = self.view.heightAnchor.constraint(equalToConstant: KeyboardView.height)
        height.priority = .defaultHigh
        height.isActive = true
        controller.didMove(toParent: self)
        hosting = controller
    }

    private static func capitalization(_ type: UITextAutocapitalizationType?) -> KeyboardCapitalization {
        switch type {
        case .sentences: .sentences
        case .words: .words
        case .allCharacters: .allCharacters
        default: .none
        }
    }

    private func apply(_ edit: KeyboardSession.HostEdit) {
        switch edit {
        case .insert(let text): textDocumentProxy.insertText(text)
        case .deleteBackward: textDocumentProxy.deleteBackward()
        }
    }
}
