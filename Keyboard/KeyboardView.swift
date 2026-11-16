import KeyboardCommon
import KeyboardKit
import LiteracyKit
import SwiftUI

/// The system keyboard's look: the bar above the keys, the
/// keys, and the bubble over a pressed letter. Shows `KeyboardController` and forwards taps; it decides
/// nothing. Only the bar reads the controller, so a keystroke redraws it and not the keys.
struct KeyboardView: View {
    static let space = "keyboard"
    /// The suggestion bar's height; the keys start below it.
    static let barHeight: CGFloat = 36
    /// The space above the first row of keys, inside the grid.
    static let gridTopPadding: CGFloat = 5
    /// Bar 36 + top 5 + four rows of 43 + three gaps of 11 + bottom 3; the system adds space above.
    static let height: CGFloat = 249

    let session: KeyboardController
    let input: KeyboardInput
    let feedback: KeyFeedback
    let apply: (HostEdit) -> Void

    @State private var bar = SuggestionBarState()
    @State private var presentation: KeyPresentation

    init(session: KeyboardController, input: KeyboardInput, feedback: KeyFeedback,
         apply: @escaping (HostEdit) -> Void) {
        self.session = session
        self.input = input
        self.feedback = feedback
        self.apply = apply
        _presentation = State(initialValue: KeyPresentation(input: input, feedback: feedback))
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                // Kept while the list is open, so the page and shift survive.
                VStack(spacing: 0) {
                    SuggestionBar(session: session, feedback: feedback, apply: apply, state: bar)
                        .padding(.bottom, 1)
                        .frame(height: Self.barHeight)
                    KeyGrid(session: session, input: input, presentation: presentation, active: !bar.expanded)
                }
                .opacity(bar.expanded ? 0 : 1).allowsHitTesting(!bar.expanded)
                if bar.expanded {
                    SuggestionList(session: session, feedback: feedback, apply: apply, state: bar)
                }
                // In the grid's space, which starts under the bar; reads only the bubbles, so a press
                // redraws nothing else.
                PopupLayer(state: presentation.popup, width: geometry.size.width)
                    .padding(.top, Self.barHeight)
            }
            .coordinateSpace(name: Self.space)
            // Height beyond the keyboard's own (the iOS 26 bug workaround's space, `IOS26KeyboardPadding`) stays
            // empty above the bar, where iOS puts its own.
            .padding(.top, max(0, geometry.size.height - Self.height))
            #if DEBUG
            // How tall the keyboard really is, for the simulator flows: less than `height` means the top is cut off.
            .overlay(alignment: .topLeading) {
                Color.clear.frame(width: 1, height: 1)
                    .accessibilityElement()
                    .accessibilityIdentifier("keyboard-size")
                    .accessibilityValue("\(Int(geometry.size.height.rounded()))")
            }
            #endif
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
    /// Semi-transparent, as the system keyboard's: the keys and bar behind it show through.
    static let popup = dynamic(light: UIColor(white: 1, alpha: 0.82), dark: UIColor(white: 0.26, alpha: 0.82))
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
    var newWords: Int?
    func insert(_ item: BarItem, session: KeyboardController, feedback: KeyFeedback,
                apply: (HostEdit) -> Void) {
        feedback.tap()
        // A candidate that is no longer on show inserts nothing.
        let text = session.choose(item)
        if !text.isEmpty { apply(.insert(text)) }
        expanded = false
    }

    /// The save finished, possibly after the insert: note the words that were new.
    func collected(_ summary: CollectionSummary?) {
        guard let summary, summary.new > 0 else { return }
        newWords = summary.new
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            newWords = nil
        }
    }
}

/// The typed text first, then the suggestions that fit, divided by thin lines, as the system's bar is; an
/// arrow at the right opens the list of all of them. With nothing typed the bar says how to look a word up.
private struct SuggestionBar: View {
    let session: KeyboardController
    let feedback: KeyFeedback
    let apply: (HostEdit) -> Void
    let state: SuggestionBarState

    var body: some View {
        content
            .onChange(of: session.lastCollection) { state.collected(session.lastCollection) }
            .onChange(of: session.items.isEmpty) { if !session.items.isEmpty { session.suggestionsShown() } }
    }

    @ViewBuilder private var content: some View {
        if let meaning = session.meaning {
            // The typed text and the cancel stay; the meaning takes the place of the suggestions.
            GeometryReader { bar in
                HStack(spacing: 0) {
                    if session.mode == .search { cancelSearch }
                    if !session.composition.isEmpty { typed(maxWidth: bar.size.width * 0.4) }
                    Text(Self.text(of: meaning))
                        .font(.footnote).lineLimit(2).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .padding(.horizontal, 12).touchable()
                        .accessibilityIdentifier("meaning")
                        .onTapGesture { session.dismissMeaning() }
                }
            }
        } else if session.composition.isEmpty {
            idle.onAppear { state.expanded = false }
        } else {
            // Fixed widths, so the items never widen the keyboard or push the arrow off the screen.
            GeometryReader { bar in
                HStack(spacing: 0) {
                    HStack(spacing: 0) {
                        if session.mode == .search { cancelSearch }
                        typed(maxWidth: bar.size.width * 0.4)
                        if !state.expanded { suggestionItems }
                    }
                    .frame(width: bar.size.width - arrowWidth, alignment: .leading).clipped()
                    if !session.items.isEmpty {
                        Image(systemName: state.expanded ? "chevron.up" : "chevron.down")
                            .contentTransition(.identity)
                            .font(.system(size: 15, weight: .semibold)).foregroundStyle(.secondary)
                            .frame(width: arrowWidth, height: bar.size.height).touchable()
                            .onTapGesture {
                                session.dismissMeaning()
                                state.expanded.toggle()
                            }
                            .accessibilityAddTraits(.isButton)
                            .accessibilityLabel(state.expanded ? "Show keys" : "Show all suggestions")
                    }
                }
            }
        }
    }

    /// Nothing typed: typing says how to look a word up, search says what it is.
    @ViewBuilder private var idle: some View {
        if session.mode == .search {
            HStack(spacing: 0) {
                cancelSearch
                Text("Search: type in your language").font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            Text("Hold space to search by meaning").font(.callout).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// Leaves search with nothing inserted.
    private var cancelSearch: some View {
        Image(systemName: "xmark.circle.fill").font(.system(size: 18)).foregroundStyle(.secondary)
            .frame(width: 44, height: KeyboardView.barHeight).touchable()
            .onTapGesture {
                feedback.tap()
                session.cancelSearch()
            }
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("Cancel search")
    }

    private let arrowWidth: CGFloat = 52

    static func text(of meaning: Meaning) -> String {
        switch meaning {
        case .lookingUp: "Looking up…"
        case .unavailable: "No translation available"
        case .found(let lines): lines.joined(separator: "; ")
        }
    }

    @ViewBuilder private var suggestionItems: some View {
        ForEach(session.items) { item in
            divider
            SuggestionCell(item, session: session, state: state, feedback: feedback, apply: apply)
        }
        if session.isWorking {
            divider
            ProgressView().padding(.horizontal, 16)
        } else if let note {
            divider
            Text(note).font(.caption).foregroundStyle(.secondary).padding(.horizontal, 12)
        }
    }

    /// What is being typed, as large as the system's candidates need no more than: its width is its own, up
    /// to `maxWidth`, and a line too long for that drops its start ("…angzhongguo"), so the newest letters
    /// stay in view and the candidates keep their room. Tapping it inserts it as typed, as the system's first
    /// slot does.
    private func typed(maxWidth: CGFloat) -> some View {
        // Its natural width, cropped at the start when it is wider than its share: the newest letters stay.
        Text(session.composition)
            .font(.system(size: 15)).lineLimit(1).fixedSize()
            .frame(maxWidth: maxWidth, alignment: .trailing).clipped()
            .padding(.horizontal, 12).frame(maxHeight: .infinity)
            .touchable()
            .accessibilityIdentifier("typed-line")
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
        return switch session.notice {
        case nil: nil
        case .translationUnavailable: "Translation isn't available"
        case .notSaving: "Couldn't save words: open literacy once"
        }
    }
}

/// Every suggestion, in place of the bar and the keys: the first row is suggestions with the
/// arrow at its right edge, as the bar was, and the rest follow in a grid that scrolls up and down.
private struct SuggestionList: View {
    let session: KeyboardController
    let feedback: KeyFeedback
    let apply: (HostEdit) -> Void
    let state: SuggestionBarState

    private let columnWidth: CGFloat = 110
    private let arrowWidth: CGFloat = 52

    var body: some View {
        GeometryReader { list in
            let columns = max(2, Int(list.size.width / columnWidth))
            let first = Array(session.items.prefix(columns - 1))
            let rest = Array(session.items.dropFirst(columns - 1))
            ScrollView {
                VStack(spacing: 0) {
                    if let meaning = session.meaning {
                        Text(SuggestionBar.text(of: meaning))
                            .font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12).padding(.vertical, 8).touchable()
                            .accessibilityIdentifier("meaning")
                            .onTapGesture { session.dismissMeaning() }
                    }
                    HStack(spacing: 0) {
                        ForEach(first) { item in cell(item, .firstRow) }
                        Image(systemName: "chevron.up")
                            .contentTransition(.identity)
                            .font(.system(size: 15, weight: .semibold)).foregroundStyle(.secondary)
                            .frame(width: arrowWidth, height: KeyboardView.barHeight).touchable()
                            .onTapGesture {
                                session.dismissMeaning()
                                state.expanded = false
                            }
                            .accessibilityAddTraits(.isButton)
                            .accessibilityLabel("Show keys")
                    }
                    .frame(height: KeyboardView.barHeight)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: columns), spacing: 0) {
                        ForEach(rest) { item in cell(item, .grid) }
                    }
                }
            }
            .scrollEdgeEffectHidden(true, for: .all)
        }
    }

    private func cell(_ item: BarItem, _ style: SuggestionCell.Style) -> some View {
        SuggestionCell(item, style: style, session: session, state: state, feedback: feedback, apply: apply)
    }
}

/// One suggestion: its text, how familiar it is, and its reading and meaning. Taps insert it and a
/// long-press shows its definitions.
private struct SuggestionCell: View {
    /// The bar's and the list's cell: a tap inserts `item`, a long press shows its meaning.
    init(_ item: BarItem, style: Style = .bar, session: KeyboardController, state: SuggestionBarState,
         feedback: KeyFeedback, apply: @escaping (HostEdit) -> Void) {
        suggestion = item
        self.style = style
        insert = { state.insert(item, session: session, feedback: feedback, apply: apply) }
        showMeaning = {
            feedback.tap()
            session.showMeaning(of: item)
        }
    }

    let suggestion: BarItem
    /// In the bar a cell is a fixed-height slot that cuts long text short; the first row of the list is
    /// the same height but shares the width; further down it fills its grid cell and shows all of it.
    enum Style { case bar, firstRow, grid }
    var style = Style.bar
    private var truncates: Bool { style != .grid }
    let insert: () -> Void
    let showMeaning: () -> Void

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
                Text(detail).font(.system(size: 10.5)).foregroundStyle(.secondary).lineLimit(truncates ? 1 : 2)
            }
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, truncates ? 14 : 8).padding(.vertical, truncates ? 0 : 6)
        .frame(minWidth: style == .bar ? 90 : nil, maxWidth: style == .bar ? 240 : .infinity,
               minHeight: style == .grid ? 52 : nil, maxHeight: truncates ? .infinity : nil)
        .touchable()
        .onTapGesture(perform: insert)
        .onLongPressGesture(minimumDuration: 0.4) { showMeaning() }
    }

    private var detail: String? {
        let parts = [suggestion.reading, suggestion.gloss].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

// MARK: - Keys

/// Where each key is in the grid, collected from the keys as they are laid out and handed to the
/// touch surface; the surface and the grid share one frame.
private struct KeyFramePreference: PreferenceKey {
    static let defaultValue: [KeyboardKey: Anchor<CGRect>] = [:]
    static func reduce(value: inout [KeyboardKey: Anchor<CGRect>], nextValue: () -> [KeyboardKey: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

/// The keys. They only draw: one `KeyTouchSurface` over them takes every touch, a key fires
/// as the system keyboard's does (letters when the finger lifts), and a key's pressed look is read
/// from its own `PressHold`, so the grid isn't rebuilt by typing.
private struct KeyGrid: View {
    let session: KeyboardController
    let input: KeyboardInput
    let presentation: KeyPresentation
    /// False while the list of suggestions covers the keys.
    let active: Bool

    private var page: KeyboardLayout.Page { input.page }

    var body: some View {
        VStack(spacing: 11) {
            if page == .letters { letterRows } else { numberRows }
            bottomRow
        }
        .padding(.horizontal, 6)
        .padding(.top, KeyboardView.gridTopPadding)
        .padding(.bottom, 3)
        .overlayPreferenceValue(KeyFramePreference.self) { anchors in
            GeometryReader { proxy in
                if active { KeyTouchSurface(input: input, frames: anchors.mapValues { proxy[$0] }, size: proxy.size) }
            }
        }
    }

    private var letterRows: some View {
        VStack(spacing: 11) {
            row("qwertyuiop")
            row("asdfghjkl").padding(.horizontal, 20)
            HStack(spacing: 14) {
                ShiftKey(input: input, look: presentation.look(of: .shift)).frame(width: 45)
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
                special(.page(page.switchKey), text: page.switchKeyLabel).frame(width: 45)
                symbols(page.rows[2])
                delete
            }
        }
    }

    private var bottomRow: some View {
        HStack(spacing: 6) {
            special(.page(page.bottomKeyTarget), text: page.bottomKeyLabel).frame(width: 93)
            if input.showsNextKeyboardKey { special(.nextKeyboard, symbol: "globe").frame(width: 44) }
            KeyCap(key: .space, look: presentation.look(of: .space), active: session.mode == .search) {
                Text(session.mode == .search ? "search" : "space").font(.system(size: 16))
            }
            special(.return, text: "return").frame(width: 93)
        }
        .frame(height: 43)
    }

    private var delete: some View {
        special(.delete, symbol: "delete.left").frame(width: 45)
    }

    private func row(_ letters: String) -> some View {
        HStack(spacing: 6) {
            ForEach(Array(letters), id: \.self) { letter in
                LetterKey(letter: letter, input: input, look: presentation.look(of: .letter(letter)))
            }
        }
        .frame(height: 43)
    }

    private func symbols(_ characters: String) -> some View {
        HStack(spacing: 6) {
            ForEach(Array(characters), id: \.self) { character in
                KeyCap(key: .symbol(String(character)), look: presentation.look(of: .symbol(String(character)))) {
                    Text(String(character)).font(.system(size: 25))
                }
            }
        }
        .frame(height: 43)
    }

    private func special(_ key: KeyboardKey, symbol: String) -> some View {
        KeyCap(key: key, look: presentation.look(of: key)) { Image(systemName: symbol).font(.system(size: 18)) }
    }

    private func special(_ key: KeyboardKey, text: String) -> some View {
        KeyCap(key: key, look: presentation.look(of: key)) { Text(text).font(.system(size: 17)) }
    }
}

/// A letter: its case follows shift, which only the letters read.
private struct LetterKey: View {
    let letter: Character
    let input: KeyboardInput
    let look: PressHold

    var body: some View {
        KeyCap(key: .letter(letter), look: look) {
            Text(input.shift == .off ? String(letter) : String(letter).uppercased()).font(.system(size: 25))
        }
    }
}

/// Shift: a light key while on, with a bar under the arrow for caps lock.
private struct ShiftKey: View {
    let input: KeyboardInput
    let look: PressHold

    var body: some View {
        KeyCap(key: .shift, look: look, active: input.shift != .off) {
            Image(systemName: symbol).font(.system(size: 17))
        }
    }

    private var symbol: String {
        switch input.shift {
        case .off: "shift"
        case .shifted: "shift.fill"
        case .capsLock: "capslock.fill"
        }
    }
}

/// A key as drawn: 9 pt corners, no shadow (the system keyboard has none), and a colour that changes
/// while it is held. It takes no touches itself; it reports where it is.
private struct KeyCap<Label: View>: View {
    let key: KeyboardKey
    let look: PressHold
    var active = false
    @ViewBuilder let label: () -> Label

    var body: some View {
        label()
            .foregroundStyle(active ? KeyColor.activeLabel : Color.primary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(look.on ? KeyColor.pressed : active ? KeyColor.active : KeyColor.key, in: RoundedRectangle(cornerRadius: 9))
            .anchorPreference(key: KeyFramePreference.self, value: .bounds) { [key: $0] }
    }
}

// MARK: - Preview bubble

/// The bubbles over the pressed letters, in the key grid's space.
private struct PopupLayer: View {
    let state: PopupState
    let width: CGFloat

    var body: some View {
        ZStack {
            ForEach(state.bubbles) { KeyPopup(key: $0, width: width) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
    }
}

/// The bubble over a pressed letter: wider than the key, joined to it by a curved neck, kept
/// inside the keyboard's edges.
private struct KeyPopup: View {
    let key: PressedKey
    let width: CGFloat

    private let bubbleWidthExtra: CGFloat = 26
    private let neck: CGFloat = 8
    /// Nothing can be drawn above the keyboard, so the room over the top row (the bar and the grid's top
    /// padding) is the most any bubble has; every row's bubble is that size, so they all match.
    private var bubbleHeight: CGFloat { KeyboardView.barHeight + KeyboardView.gridTopPadding - neck - 2 }

    var body: some View {
        ZStack {
            PopupShape(key: key.frame, bubble: bubble, neck: neck)
                .fill(KeyColor.popup)
                .shadow(color: KeyColor.shadow, radius: 2, x: 0, y: 1)
            Text(key.text).font(.system(size: bubbleHeight * 0.65)).foregroundStyle(.primary)
                .position(x: bubble.midX, y: bubble.midY)
            #if DEBUG
            // Where the bubble is, for the simulator flows.
            Color.clear.frame(width: bubble.width, height: bubble.height)
                .position(x: bubble.midX, y: bubble.midY)
                .accessibilityElement().accessibilityIdentifier("key-bubble")
            #endif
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
