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
    @State private var bar = SuggestionBarState()

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    SuggestionBar(session: session, feedback: feedback, apply: apply, state: bar)
                        .padding(.bottom, 1)
                        .frame(height: 36)
                    ZStack {
                        // Kept while the list is open, so the page and shift survive.
                        KeyGrid(session: session, feedback: feedback, apply: apply, nextKeyboard: nextKeyboard,
                                pressed: $pressed)
                            .opacity(bar.expanded ? 0 : 1).allowsHitTesting(!bar.expanded)
                        if bar.expanded {
                            SuggestionList(session: session, feedback: feedback, apply: apply, state: bar)
                        }
                    }
                }
                if let pressed { KeyPopup(key: pressed, width: geometry.size.width) }
            }
            .coordinateSpace(name: Self.space)
            .transaction { $0.animation = nil }
            .onAppear { KeyboardFrames.keysShown() }
        }
    }
}

// MARK: - Touch

private extension View {
    /// The whole frame takes touches. A shape alone isn't enough in a keyboard extension: only drawn
    /// pixels respond, so the fill is drawn, nearly invisible.
    func touchable() -> some View {
        background(Color.white.opacity(0.001)).contentShape(Rectangle())
    }
}

// MARK: - Colours

/// The system keyboard's colours, light and dark.
private enum KeyColor {
    /// Every key, letter or function, is one colour in the system keyboard.
    static let key = dynamic(light: .white, dark: UIColor(white: 0.24, alpha: 1))
    /// The shift key while it is on: a light key.
    static let active = dynamic(light: .white, dark: UIColor(white: 0.9, alpha: 1))
    static let activeLabel = Color.black
    static let pressed = dynamic(light: .white, dark: UIColor(white: 0.34, alpha: 1))
    static let popup = dynamic(light: .white, dark: UIColor(white: 0.26, alpha: 1))
    static let shadow = dynamic(light: UIColor(white: 0, alpha: 0.15), dark: .clear)

    private static func dynamic(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
}

// MARK: - Bar

/// What the bar and the list of all suggestions share: whether the list is open, the definitions on
/// show, and the "+N new" note after an insert.
@MainActor @Observable
private final class SuggestionBarState {
    var expanded = false
    var definitionsOf: Suggestion?
    var newWords: Int?

    func insert(_ suggestion: Suggestion, session: KeyboardSession, feedback: KeyFeedback,
                apply: (KeyboardSession.HostEdit) -> Void) {
        feedback.tap()
        apply(.insert(session.choose(suggestion)))
        definitionsOf = nil
        expanded = false
        guard let collected = session.lastCollection, collected.new > 0 else { return }
        newWords = collected.new
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            newWords = nil
        }
    }
}

/// The typed text first, then the suggestions that fit, divided by thin lines, as the system's bar is;
/// an arrow at the right opens the list of all of them (FR-004, FR-006, FR-008, FR-017, FR-029).
private struct SuggestionBar: View {
    let session: KeyboardSession
    let feedback: KeyFeedback
    let apply: (KeyboardSession.HostEdit) -> Void
    let state: SuggestionBarState

    var body: some View {
        if let definitionsOf = state.definitionsOf {
            ScrollView {
                Text(definitionsOf.definitions.joined(separator: "; "))
                    .font(.footnote).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12)
            }
            .touchable()
            .onTapGesture { state.definitionsOf = nil }
        } else if session.composition.isEmpty {
            Text("Type in your language").font(.callout).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onAppear { state.expanded = false }
        } else {
            // Fixed widths, so the items never widen the keyboard or push the arrow off the screen.
            GeometryReader { bar in
                HStack(spacing: 0) {
                    HStack(spacing: 0) {
                        typed
                        if !state.expanded { suggestionItems }
                    }
                    .frame(width: bar.size.width - arrowWidth, alignment: .leading).clipped()
                    if !session.suggestions.isEmpty {
                        Image(systemName: state.expanded ? "chevron.up" : "chevron.down")
                            .contentTransition(.identity)
                            .font(.system(size: 15, weight: .semibold)).foregroundStyle(.secondary)
                            .frame(width: arrowWidth, height: bar.size.height).touchable()
                            .onTapGesture { state.expanded.toggle() }
                            .accessibilityAddTraits(.isButton)
                            .accessibilityLabel(state.expanded ? "Show keys" : "Show all suggestions")
                    }
                }
            }
        }
    }

    private let arrowWidth: CGFloat = 52

    @ViewBuilder private var suggestionItems: some View {
        ForEach(session.suggestions) { suggestion in
            divider
            SuggestionCell(suggestion: suggestion,
                           insert: { state.insert(suggestion, session: session, feedback: feedback, apply: apply) },
                           showDefinitions: { state.definitionsOf = suggestion })
        }
        if session.status == .translating {
            divider
            ProgressView().padding(.horizontal, 16)
        } else if let note {
            divider
            Text(note).font(.caption).foregroundStyle(.secondary).padding(.horizontal, 12)
        }
    }

    /// Tapping it inserts what was typed, as the system's first slot does.
    private var typed: some View {
        Text(session.composition)
            .font(.system(size: 17)).lineLimit(1)
            .padding(.horizontal, 14).frame(minWidth: 90, maxHeight: .infinity)
            .touchable()
            .onTapGesture {
                feedback.tap()
                state.expanded = false
                apply(session.returnKey())
            }
    }

    private var divider: some View {
        Rectangle().fill(Color(.separator)).frame(width: 0.5, height: 26)
    }

    private var note: String? {
        if let newWords = state.newWords { return "+\(newWords) new" }
        return switch session.status {
        case .ready, .translating: nil
        case .translationUnavailable: "Translation isn't available"
        case .notSaving: "Not saving words: allow Full Access in Settings"
        }
    }
}

/// Every suggestion, in a grid that scrolls up and down, in place of the keys (FR-029).
private struct SuggestionList: View {
    let session: KeyboardSession
    let feedback: KeyFeedback
    let apply: (KeyboardSession.HostEdit) -> Void
    let state: SuggestionBarState

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 0)], spacing: 0) {
                ForEach(session.suggestions) { suggestion in
                    SuggestionCell(suggestion: suggestion, truncates: false,
                                   insert: { state.insert(suggestion, session: session, feedback: feedback, apply: apply) },
                                   showDefinitions: { state.definitionsOf = suggestion })
                }
            }
        }
        .scrollEdgeEffectHidden(true, for: .all)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// One suggestion: its text, how familiar it is, and its reading and meaning. Taps insert it and a
/// long-press shows its definitions (FR-008).
private struct SuggestionCell: View {
    let suggestion: Suggestion
    /// In the bar a cell is a fixed-height slot that cuts long text short; in the list it fills its grid
    /// cell and shows all of it.
    var truncates = true
    let insert: () -> Void
    let showDefinitions: () -> Void

    var body: some View {
        VStack(spacing: 1) {
            HStack(spacing: 4) {
                Text(suggestion.text).font(.system(size: 18)).lineLimit(truncates ? 1 : nil)
                if let familiarity = suggestion.familiarity {
                    Text("\(familiarity.rawValue)").font(.caption2).padding(.horizontal, 4)
                        .background(.tint.opacity(0.25), in: Capsule())
                }
            }
            if let detail {
                Text(detail).font(.system(size: 10.5)).foregroundStyle(.secondary).lineLimit(truncates ? 1 : nil)
            }
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, truncates ? 14 : 8).padding(.vertical, truncates ? 0 : 6)
        .frame(minWidth: truncates ? 90 : nil, maxWidth: truncates ? 240 : .infinity,
               minHeight: truncates ? nil : 52, maxHeight: truncates ? .infinity : nil)
        .touchable()
        .onTapGesture(perform: insert)
        .onLongPressGesture { if !suggestion.definitions.isEmpty { showDefinitions() } }
    }

    private var detail: String? {
        let parts = [suggestion.reading, suggestion.gloss].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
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

    @State private var page = KeyboardLayout.Page.letters
    @State private var shifted = false

    var body: some View {
        VStack(spacing: 11) {
            if page == .letters { letterRows } else { numberRows }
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
            symbols(page.rows[0])
            symbols(page.rows[1])
            HStack(spacing: 14) {
                special(text: page.switchKeyLabel) { page = page.switchKey }.frame(width: 45)
                symbols(page.rows[2])
                delete
            }
        }
    }

    private var bottomRow: some View {
        HStack(spacing: 6) {
            special(text: page.bottomKeyLabel) { page = page.bottomKeyTarget }
                .frame(width: 93)
            if let nextKeyboard { special(symbol: "globe", action: nextKeyboard).frame(width: 44) }
            KeyTouch(feedback: feedback, pressed: $pressed,
                     action: { if let edit = session.space() { apply(edit) } }) {
                Color.clear
            }
            special(text: "return") { apply(session.returnKey()) }.frame(width: 93)
        }
        .frame(height: 43)
    }

    private var shift: some View {
        KeyTouch(active: shifted, feedback: feedback,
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
                KeyTouch(feedback: feedback, pressed: $pressed, popup: text,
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
                KeyTouch(feedback: feedback, pressed: $pressed,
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
        KeyTouch(feedback: feedback, pressed: $pressed, action: action) {
            Image(systemName: symbol).font(.system(size: 18))
        }
    }

    private func special(text: String, action: @escaping () -> Void) -> some View {
        KeyTouch(feedback: feedback, pressed: $pressed, action: action) {
            Text(text).font(.system(size: 17))
        }
    }
}

/// A key: 5 pt corners, no shadow (the system keyboard has none), and a colour that changes while it is held.
/// Runs `action` with feedback the moment a finger lands.
private struct KeyTouch<Label: View>: View {
    var active = false
    let feedback: KeyFeedback
    @Binding var pressed: PressedKey?
    var popup: String?
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    @State private var down = false
    @State private var hold = PressHold()
    @State private var frame = CGRect.zero

    var body: some View {
        label()
            .foregroundStyle(active ? KeyColor.activeLabel : Color.primary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(hold.on ? KeyColor.pressed : active ? KeyColor.active : KeyColor.key, in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(KeyboardView.space)) } action: { frame = $0 }
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !down else { return }
                    down = true
                    hold.press()
                    KeyboardFrames.touchLanded()
                    feedback.tap()
                    if let popup { pressed = PressedKey(text: popup, frame: frame) }
                    // After the next frame, so the key and bubble draw before the typing work runs.
                    DispatchQueue.main.async { action() }
                }
                .onEnded { _ in
                    down = false
                    hold.release { if pressed?.frame == frame { pressed = nil } }
                })
    }
}

/// A key's pressed look, kept for a moment after a quick tap so it is always seen, as on the
/// system keyboard.
@MainActor @Observable
private final class PressHold {
    private(set) var on = false
    private var token = 0
    private var since = Date.distantPast

    func press() {
        on = true
        token += 1
        since = .now
    }

    /// Calls `done` once the pressed look has shown long enough, unless the key is pressed again.
    func release(done: @escaping () -> Void = {}) {
        let mine = token
        let wait = max(0, 0.08 - Date.now.timeIntervalSince(since))
        Task {
            try? await Task.sleep(for: .seconds(wait))
            guard token == mine else { return }
            on = false
            done()
        }
    }
}

/// Delete, repeating while held (FR-003).
private struct DeleteKey: View {
    let feedback: KeyFeedback
    let apply: () -> Void
    @State private var repeating: Task<Void, Never>?
    @State private var hold = PressHold()

    var body: some View {
        Image(systemName: "delete.left").font(.system(size: 18))
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(hold.on ? KeyColor.pressed : KeyColor.key, in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard repeating == nil else { return }
                    hold.press()
                    feedback.tap()
                    DispatchQueue.main.async { apply() }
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
                    hold.release()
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
    /// The top row has less room above it (the bar), so its bubble is shorter than the others'.
    private var neck: CGFloat { key.frame.minY < 70 ? 8 : 14 }
    private var bubbleHeight: CGFloat { min(52, key.frame.minY - neck - 2) }

    var body: some View {
        ZStack {
            PopupShape(key: key.frame, bubble: bubble, neck: neck)
                .fill(KeyColor.popup)
                .shadow(color: KeyColor.shadow, radius: 2, x: 0, y: 1)
            Text(key.text).font(.system(size: bubbleHeight * 0.65)).foregroundStyle(.primary)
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
