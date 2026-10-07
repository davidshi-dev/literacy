import KeyboardCommon
import KeyboardKit
import LiteracyKit
import SwiftUI
import UIKit

/// The system-facing half of the keyboard: hosts the SwiftUI view and writes edits to the host
/// field. Everything else is `KeyboardController` and `KeyboardInput` (004-keyboard-translate-and-capture).
/// The view is built once; each time the keyboard appears it only resets for the field and starts the
/// background loading (FR-036).
final class KeyboardViewController: UIInputViewController {
    private let session = KeyboardController()
    private let feedback = KeyFeedback(haptics: false)
    private var input: KeyboardInput?

    override func viewDidLoad() {
        super.viewDidLoad()
        let apply: (HostEdit) -> Void = { [weak self] in self?.apply($0) }
        let input = KeyboardInput(session: session, apply: apply,
                                  nextKeyboard: { [weak self] in self?.advanceToNextInputMode() })
        input.onHoldSpace = { [weak self] in
            self?.feedback.tap()
            self?.session.holdSpace()
        }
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
        feedback.haptics = KeyboardSettingsStore(defaults: AppGroup.defaults).haptics
        input?.showsNextKeyboardKey = needsInputModeSwitchKey
        input?.reset(for: Self.capitalization(textDocumentProxy.autocapitalizationType))
        KeyboardServices.attach(to: session)
    }

    private static func capitalization(_ type: UITextAutocapitalizationType?) -> KeyboardCapitalization {
        switch type {
        case .sentences: .sentences
        case .words: .words
        case .allCharacters: .allCharacters
        default: .none
        }
    }

    private func apply(_ edit: HostEdit) {
        switch edit {
        case .insert(let text): textDocumentProxy.insertText(text)
        case .deleteBackward: textDocumentProxy.deleteBackward()
        }
    }
}
