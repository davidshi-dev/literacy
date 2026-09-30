import LiteracyKit
import SwiftUI

/// The system keyboard's look (004-keyboard-translate-and-capture FR-028): the bar above the keys, the
/// keys, and the bubble over a pressed letter. Shows `KeyboardSession` and forwards taps; it decides
/// nothing. Only the bar reads the session, so a keystroke redraws it and not the keys (SC-004).
struct KeyboardView: View {
    static let space = "keyboard"
    /// Bar 36 + top 5 + four rows of 43 + three gaps of 11 + bottom 3; the system adds space above.
    static let height: CGFloat = 249

    let session: KeyboardSession
    let feedback: KeyFeedback
    let apply: (KeyboardSession.HostEdit) -> Void
    let nextKeyboard: (() -> Void)?

    @State private var pressed: PressedKey?

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    SuggestionBar(session: session, feedback: feedback, apply: apply)
                        .frame(height: 36)
                    KeyGrid(session: session, feedback: feedback, apply: apply, nextKeyboard: nextKeyboard,
                            pressed: $pressed)
                }
                if let pressed { KeyPopup(key: pressed, width: geometry.size.width) }
            }
            .coordinateSpace(name: Self.space)
        }
    }
}

// MARK: - Colours

/// The system keyboard's colours, light and dark.
private enum KeyColor {
    static let letter = dynamic(light: .white, dark: UIColor(white: 1, alpha: 0.3))
    /// White like the letters in light appearance, as the system's are.
    static let special = dynamic(light: .white, dark: UIColor(white: 1, alpha: 0.15))
    static let popup = dynamic(light: .white, dark: UIColor(white: 0.42, alpha: 1))
    static let shadow = Color.black.opacity(0.15)

    private static func dynamic(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
}

// MARK: - Bar

/// The typed text first, then the suggestions, divided by thin lines, as the system's bar is
/// (FR-004, FR-006, FR-008, FR-017).
private struct SuggestionBar: View {
    let session: KeyboardSession
    let feedback: KeyFeedback
    let apply: (KeyboardSession.HostEdit) -> Void

    @State private var definitionsOf: Suggestion?
    @State private var newWords: Int?

    var body: some View {
        if let definitionsOf {
            ScrollView {
                Text(definitionsOf.definitions.joined(separator: "; "))
                    .font(.footnote).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12)
            }
            .contentShape(Rectangle())
            .onTapGesture { self.definitionsOf = nil }
        } else if session.composition.isEmpty {
            Text("Type in your language").font(.callout).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    typed
                    ForEach(session.suggestions) { suggestion in
                        divider
                        item(suggestion)
                    }
                    if session.status == .translating {
                        divider
                        ProgressView().padding(.horizontal, 16)
                    } else if let note {
                        divider
                        Text(note).font(.caption).foregroundStyle(.secondary).padding(.horizontal, 12)
                    }
                }
            }
        }
    }

    /// Tapping it inserts what was typed, as the system's first slot does.
    private var typed: some View {
        Text(session.composition)
            .font(.system(size: 17)).lineLimit(1)
            .padding(.horizontal, 14).frame(minWidth: 90, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture {
                feedback.tap()
                apply(session.returnKey())
            }
    }

    private func item(_ suggestion: Suggestion) -> some View {
        VStack(spacing: 1) {
            HStack(spacing: 4) {
                Text(suggestion.text).font(.system(size: 18)).lineLimit(1)
                if let familiarity = suggestion.familiarity {
                    Text("\(familiarity.rawValue)").font(.caption2).padding(.horizontal, 4)
                        .background(.tint.opacity(0.25), in: Capsule())
                }
            }
            if let detail = detail(suggestion) {
                Text(detail).font(.system(size: 10.5)).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(.horizontal, 14).frame(minWidth: 90, maxWidth: 240, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { insert(suggestion) }
        .onLongPressGesture { if !suggestion.definitions.isEmpty { definitionsOf = suggestion } }
    }

    private func detail(_ suggestion: Suggestion) -> String? {
        let parts = [suggestion.reading, suggestion.gloss].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var divider: some View {
        Rectangle().fill(Color(.separator)).frame(width: 0.5, height: 26)
    }

    private var note: String? {
        if let newWords { return "+\(newWords) new" }
        return switch session.status {
        case .ready, .translating: nil
        case .translationUnavailable: "Translation isn't available"
        case .notSaving: "Not saving words: allow Full Access in Settings"
        }
    }

    private func insert(_ suggestion: Suggestion) {
        feedback.tap()
        apply(.insert(session.choose(suggestion)))
        definitionsOf = nil
        guard let collected = session.lastCollection, collected.new > 0 else { return }
        newWords = collected.new
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            newWords = nil
        }
    }
}

// MARK: - Keys

/// A pressed letter and where it is, for the bubble drawn over the keyboard.
private struct PressedKey: Equatable {
    let text: String
    let frame: CGRect
}

/// The keys (FR-003). Reads nothing from the session while drawing, so typing doesn't redraw it; a
/// key fires when touched, as the system keyboard's does.
private struct KeyGrid: View {
    let session: KeyboardSession
    let feedback: KeyFeedback
    let apply: (KeyboardSession.HostEdit) -> Void
    let nextKeyboard: (() -> Void)?
    @Binding var pressed: PressedKey?

    private enum Layer { case letters, numbers }

    @State private var layer = Layer.letters
    @State private var shifted = false

    var body: some View {
        VStack(spacing: 11) {
            if layer == .letters { letterRows } else { numberRows }
            bottomRow
        }
        .padding(.horizontal, 6)
        .padding(.top, 5)
        .padding(.bottom, 3)
    }

    private var letterRows: some View {
        VStack(spacing: 11) {
            row("qwertyuiop")
            row("asdfghjkl").padding(.horizontal, 20)
            HStack(spacing: 14) {
                shift
                row("zxcvbnm")
                delete
            }
        }
    }

    private var numberRows: some View {
        VStack(spacing: 11) {
            symbols("1234567890")
            symbols("-/:;()$&@\"")
            HStack(spacing: 14) {
                Spacer().frame(width: 45)
                symbols(".,?!'")
                delete
            }
        }
    }

    private var bottomRow: some View {
        HStack(spacing: 6) {
            special(text: layer == .letters ? "123" : "ABC") { layer = layer == .letters ? .numbers : .letters }
                .frame(width: 93)
            if let nextKeyboard { special(symbol: "globe", action: nextKeyboard).frame(width: 44) }
            KeyTouch(kind: .letter, pressedKind: .special, feedback: feedback, pressed: $pressed,
                     action: { if let edit = session.space() { apply(edit) } }) {
                Color.clear
            }
            special(text: "return") { apply(session.returnKey()) }.frame(width: 93)
        }
        .frame(height: 43)
    }

    private var shift: some View {
        KeyTouch(kind: shifted ? .letter : .special, pressedKind: shifted ? .special : .letter, feedback: feedback,
                 pressed: $pressed, action: { shifted.toggle() }) {
            Image(systemName: shifted ? "shift.fill" : "shift").font(.system(size: 17))
        }
        .frame(width: 45)
    }

    private var delete: some View {
        DeleteKey(feedback: feedback) { if let edit = session.backspace() { apply(edit) } }
            .frame(width: 45)
    }

    private func row(_ letters: String) -> some View {
        HStack(spacing: 6) {
            ForEach(Array(letters), id: \.self) { letter in
                let text = shifted ? letter.uppercased() : String(letter)
                KeyTouch(kind: .letter, pressedKind: .letter, feedback: feedback, pressed: $pressed, popup: text,
                         action: {
                    session.type(text)
                    shifted = false
                }) {
                    Text(text).font(.system(size: 25))
                }
            }
        }
        .frame(height: 43)
    }

    private func symbols(_ characters: String) -> some View {
        HStack(spacing: 6) {
            ForEach(Array(characters), id: \.self) { character in
                KeyTouch(kind: .letter, pressedKind: .letter, feedback: feedback, pressed: $pressed,
                         popup: String(character), action: {
                    session.symbol(String(character)).forEach(apply)
                }) {
                    Text(String(character)).font(.system(size: 25))
                }
            }
        }
        .frame(height: 43)
    }

    private func special(symbol: String, action: @escaping () -> Void) -> some View {
        KeyTouch(kind: .special, pressedKind: .letter, feedback: feedback, pressed: $pressed, action: action) {
            Image(systemName: symbol).font(.system(size: 18))
        }
    }

    private func special(text: String, action: @escaping () -> Void) -> some View {
        KeyTouch(kind: .special, pressedKind: .letter, feedback: feedback, pressed: $pressed, action: action) {
            Text(text).font(.system(size: 17))
        }
    }
}

/// A key: 5 pt corners, a 1 pt shadow under it, and a colour that changes while it is held.
/// Runs `action` with feedback the moment a finger lands.
private struct KeyTouch<Label: View>: View {
    enum Kind { case letter, special }

    let kind: Kind
    let pressedKind: Kind
    let feedback: KeyFeedback
    @Binding var pressed: PressedKey?
    var popup: String?
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    @State private var down = false
    @State private var frame = CGRect.zero

    var body: some View {
        label()
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(color(down ? pressedKind : kind), in: RoundedRectangle(cornerRadius: 9))
            .shadow(color: KeyColor.shadow, radius: 0, x: 0, y: 1)
            .contentShape(Rectangle())
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(KeyboardView.space)) } action: { frame = $0 }
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !down else { return }
                    down = true
                    feedback.tap()
                    if let popup { pressed = PressedKey(text: popup, frame: frame) }
                    action()
                }
                .onEnded { _ in
                    down = false
                    pressed = nil
                })
    }

    private func color(_ kind: Kind) -> Color { kind == .letter ? KeyColor.letter : KeyColor.special }
}

/// Delete, repeating while held (FR-003).
private struct DeleteKey: View {
    let feedback: KeyFeedback
    let apply: () -> Void
    @State private var repeating: Task<Void, Never>?
    @State private var down = false

    var body: some View {
        Image(systemName: "delete.left").font(.system(size: 18))
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(down ? KeyColor.letter : KeyColor.special, in: RoundedRectangle(cornerRadius: 9))
            .shadow(color: KeyColor.shadow, radius: 0, x: 0, y: 1)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard repeating == nil else { return }
                    down = true
                    feedback.tap()
                    apply()
                    repeating = Task {
                        try? await Task.sleep(for: .milliseconds(400))
                        while !Task.isCancelled {
                            feedback.tap()
                            apply()
                            try? await Task.sleep(for: .milliseconds(80))
                        }
                    }
                }
                .onEnded { _ in
                    down = false
                    repeating?.cancel()
                    repeating = nil
                })
    }
}

// MARK: - Preview bubble

/// The bubble over a pressed letter: wider than the key, joined to it by a curved neck, kept
/// inside the keyboard's edges.
private struct KeyPopup: View {
    let key: PressedKey
    let width: CGFloat

    private let bubbleWidthExtra: CGFloat = 26
    private let bubbleHeight: CGFloat = 52
    private let neck: CGFloat = 14

    var body: some View {
        ZStack {
            PopupShape(key: key.frame, bubble: bubble, neck: neck)
                .fill(KeyColor.popup)
                .shadow(color: KeyColor.shadow, radius: 2, x: 0, y: 1)
            Text(key.text).font(.system(size: 34)).foregroundStyle(.primary)
                .position(x: bubble.midX, y: bubble.midY)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    private var bubble: CGRect {
        let bubbleWidth = key.frame.width + bubbleWidthExtra
        let x = min(max(key.frame.midX - bubbleWidth / 2, 2), width - bubbleWidth - 2)
        return CGRect(x: x, y: key.frame.minY - neck - bubbleHeight, width: bubbleWidth, height: bubbleHeight)
    }
}

private struct PopupShape: Shape {
    let key: CGRect
    let bubble: CGRect
    let neck: CGFloat

    func path(in rect: CGRect) -> Path {
        let r: CGFloat = 10
        let k: CGFloat = 9
        let joinY = bubble.maxY
        let footY = joinY + neck
        var path = Path()
        path.move(to: CGPoint(x: bubble.minX + r, y: bubble.minY))
        path.addLine(to: CGPoint(x: bubble.maxX - r, y: bubble.minY))
        path.addArc(center: CGPoint(x: bubble.maxX - r, y: bubble.minY + r), radius: r,
                    startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: bubble.maxX, y: joinY - r))
        path.addQuadCurve(to: CGPoint(x: key.maxX, y: footY), control: CGPoint(x: bubble.maxX, y: joinY + 2))
        path.addLine(to: CGPoint(x: key.maxX, y: key.maxY - k))
        path.addArc(center: CGPoint(x: key.maxX - k, y: key.maxY - k), radius: k,
                    startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        path.addLine(to: CGPoint(x: key.minX + k, y: key.maxY))
        path.addArc(center: CGPoint(x: key.minX + k, y: key.maxY - k), radius: k,
                    startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        path.addLine(to: CGPoint(x: key.minX, y: footY))
        path.addQuadCurve(to: CGPoint(x: bubble.minX, y: joinY - r), control: CGPoint(x: bubble.minX, y: joinY + 2))
        path.addLine(to: CGPoint(x: bubble.minX, y: bubble.minY + r))
        path.addArc(center: CGPoint(x: bubble.minX + r, y: bubble.minY + r), radius: r,
                    startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        path.closeSubpath()
        return path
    }
}
