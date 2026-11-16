import KeyboardCommon
import KeyboardKit
import LiteracyKit
import SwiftUI
import UIKit

/// The system-facing half of the keyboard: hosts the SwiftUI view and writes edits to the host
/// field. Everything else is `KeyboardController` and `KeyboardInput` (004-keyboard-translate-and-capture).
/// The view is built once; each time the keyboard appears it only resets for the field and starts the
/// background loading.
final class KeyboardViewController: UIInputViewController {
    private let session = KeyboardController(events: .usage(writer: .group))
    private let feedback = KeyFeedback(haptics: false)
    private var input: KeyboardInput?
    private var heightConstraint: NSLayoutConstraint?
    /// The iOS 26 bug workaround's space above the keyboard this showing, decided once per showing.
    private var topSpace: CGFloat = 0
    private var sizedThisShowing = false
    /// The field the keyboard is typing into; another field starts with nothing composed.
    private var document: UUID?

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
        // The keyboard sizes itself: without `allowsSelfSizing` the system ignores the height below and can
        // give the keyboard a sliver, which cuts off its top row. Just under required, so the system's own
        // constraints can't win on some appearances and not others.
        (view as? UIInputView)?.allowsSelfSizing = true
        controller.safeAreaRegions = []
        let height = view.heightAnchor.constraint(equalToConstant: KeyboardView.height)
        height.priority = UILayoutPriority(999)
        height.isActive = true
        heightConstraint = height
        controller.didMove(toParent: self)
    }

    /// The height is asserted again each time the keyboard appears and lays out: the system may have
    /// changed it while another keyboard was showing.
    private func assertHeight() {
        guard let heightConstraint else { return }
        let height = KeyboardView.height + topSpace
        if heightConstraint.constant != height { heightConstraint.constant = height }
        if !heightConstraint.isActive { heightConstraint.isActive = true }
    }

    override func updateViewConstraints() {
        assertHeight()
        super.updateViewConstraints()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        assertHeight()
        view.setNeedsLayout()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        assertHeight()
        KeyboardFrames.appearing()
        feedback.haptics = KeyboardSettingsStore(defaults: AppGroup.defaults).haptics
        input?.showsNextKeyboardKey = needsInputModeSwitchKey
        document = currentDocument
        input?.reset(for: Self.capitalization(textDocumentProxy.autocapitalizationType))
        KeyboardServices.attach(to: session)
    }

    /// iOS 26 bug workaround (`IOS26KeyboardPadding`): the first height iOS gives after the full-screen placeholder
    /// tells a first showing, which iOS doesn't pad, from the rest. Not on the simulator, which doesn't pad (R23).
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        #if !targetEnvironment(simulator)
        let height = view.bounds.height
        guard !sizedThisShowing, let screen = view.window?.windowScene?.screen.bounds.height, height < screen else { return }
        sizedThisShowing = true
        topSpace = IOS26KeyboardPadding.topSpace(firstHeight: height, keyboardHeight: KeyboardView.height)
        if topSpace > 0 { assertHeight() }
        #endif
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        session.endSession()
        sizedThisShowing = false
        topSpace = 0
    }

    /// The host moved to another field (the keyboard isn't always shown again for it): what was composed
    /// for the last one is dropped. Our own insertions keep the same field.
    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        // Without an identifier there is nothing to compare; the keyboard appearing resets it.
        guard let current = currentDocument, current != document else { return }
        document = current
        input?.reset(for: Self.capitalization(textDocumentProxy.autocapitalizationType))
    }

    /// The field's identifier. Declared non-optional, but the host can leave it unset, and reading it
    /// as a `UUID` then traps, so it is read as an object.
    private var currentDocument: UUID? {
        let proxy = textDocumentProxy as AnyObject
        guard proxy.responds(to: NSSelectorFromString("documentIdentifier")) else { return nil }
        return proxy.value(forKey: "documentIdentifier") as? UUID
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
