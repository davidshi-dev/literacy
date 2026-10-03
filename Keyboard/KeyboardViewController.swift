import LiteracyKit
import SwiftUI
import UIKit

/// The system-facing half of the keyboard: hosts the SwiftUI view and writes edits to the host
/// field. Everything else is `KeyboardSession` and `KeyboardInput` (004-keyboard-translate-and-capture).
/// The view is built once; each time the keyboard appears it only resets for the field and starts the
/// background loading (FR-036).
final class KeyboardViewController: UIInputViewController {
    private let session = KeyboardSession()
    private let feedback = KeyFeedback(haptics: false)
    private var input: KeyboardInput?

    override func viewDidLoad() {
        super.viewDidLoad()
        let apply: (KeyboardSession.HostEdit) -> Void = { [weak self] in self?.apply($0) }
        let input = KeyboardInput(session: session, apply: apply,
                                  nextKeyboard: { [weak self] in self?.advanceToNextInputMode() })
        self.input = input
        let controller = UIHostingController(rootView: KeyboardView(session: session, input: input,
                                                                    feedback: feedback, apply: apply))
        controller.view.backgroundColor = .clear
        controller.view.translatesAutoresizingMaskIntoConstraints = false
        addChild(controller)
        view.addSubview(controller.view)
        NSLayoutConstraint.activate([
            controller.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            controller.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            controller.view.topAnchor.constraint(equalTo: view.topAnchor),
            controller.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        let height = view.heightAnchor.constraint(equalToConstant: KeyboardView.height)
        height.priority = .defaultHigh
        height.isActive = true
        controller.didMove(toParent: self)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        KeyboardFrames.appearing()
        let defaults = hasFullAccess ? AppGroup.defaults : .standard
        feedback.haptics = KeyboardSettingsStore(defaults: defaults).haptics
        input?.showsNextKeyboardKey = needsInputModeSwitchKey
        input?.reset(for: Self.capitalization(textDocumentProxy.autocapitalizationType))
        KeyboardServices.attach(to: session, hasFullAccess: hasFullAccess)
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
