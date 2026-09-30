import LiteracyKit
import SwiftUI

/// The keys and the suggestion bar (004-keyboard-translate-and-capture FR-003, FR-004, FR-006, FR-008, FR-017).
/// Shows `KeyboardSession` and forwards taps; it decides nothing.
struct KeyboardView: View {
    let session: KeyboardSession
    let apply: (KeyboardSession.HostEdit) -> Void
    let nextKeyboard: (() -> Void)?

    private enum Layer { case letters, numbers }
    private enum Shift { case off, once }

    @State private var layer = Layer.letters
    @State private var shift = Shift.off
    @State private var definitionsOf: Suggestion?
    @State private var newWords: Int?

    var body: some View {
        VStack(spacing: 6) {
            bar
            if layer == .letters { letterRows } else { numberRows }
            bottomRow
        }
        .padding(.horizontal, 3)
        .padding(.vertical, 6)
        .background(Color(.secondarySystemBackground))
    }

    // MARK: Composition and suggestions

    private var bar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(session.composition.isEmpty ? "Type in your language" : session.composition)
                    .foregroundStyle(session.composition.isEmpty ? .secondary : .primary)
                    .lineLimit(1)
                Spacer()
                if let note { Text(note).font(.caption).foregroundStyle(.secondary) }
            }
            .font(.callout)
            .padding(.horizontal, 8)
            suggestionsRow
        }
        .frame(height: 76)
    }

    @ViewBuilder private var suggestionsRow: some View {
        if let definitionsOf {
            ScrollView {
                Text(definitionsOf.definitions.joined(separator: "; "))
                    .font(.footnote).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8)
            }
            .onTapGesture { self.definitionsOf = nil }
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(session.suggestions) { suggestion in chip(suggestion) }
                }
                .padding(.horizontal, 4)
            }
        }
    }

    private func chip(_ suggestion: Suggestion) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text(suggestion.text).font(.title3)
                if let familiarity = suggestion.familiarity {
                    Text("\(familiarity.rawValue)").font(.caption2).padding(.horizontal, 4)
                        .background(.tint.opacity(0.25), in: Capsule())
                }
            }
            if let reading = suggestion.reading { Text(reading).font(.caption2).foregroundStyle(.secondary) }
            if let gloss = suggestion.gloss { Text(gloss).font(.caption2).lineLimit(1) }
        }
        .frame(maxWidth: 220, alignment: .leading)
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 8))
        .onTapGesture { insert(suggestion) }
        .onLongPressGesture { if !suggestion.definitions.isEmpty { definitionsOf = suggestion } }
    }

    private var note: String? {
        if let newWords { return "+\(newWords) new" }
        return switch session.status {
        case .ready: session.directionLabel
        case .noMatch: "No match"
        case .translating: "Translating…"
        case .translationUnavailable: "Words only: translation isn't installed"
        case .notSaving: "Not saving words: allow Full Access in Settings"
        }
    }

    private func insert(_ suggestion: Suggestion) {
        apply(.insert(session.choose(suggestion)))
        definitionsOf = nil
        guard let collected = session.lastCollection, collected.new > 0 else { return }
        newWords = collected.new
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            newWords = nil
        }
    }

    // MARK: Keys

    private var letterRows: some View {
        VStack(spacing: 8) {
            row("qwertyuiop")
            row("asdfghjkl")
            HStack(spacing: 6) {
                special(shift == .once ? "shift.fill" : "shift") { shift = shift == .once ? .off : .once }
                    .frame(width: 44)
                row("zxcvbnm")
                DeleteKey(apply: { if let edit = session.backspace() { apply(edit) } })
                    .frame(width: 44)
            }
        }
    }

    private var numberRows: some View {
        VStack(spacing: 8) {
            symbols("1234567890")
            symbols("-/:;()$&@\"")
            HStack(spacing: 6) {
                symbols(".,?!'")
                DeleteKey(apply: { if let edit = session.backspace() { apply(edit) } }).frame(width: 60)
            }
        }
    }

    private var bottomRow: some View {
        HStack(spacing: 6) {
            special(layer == .letters ? "123" : "ABC") { layer = layer == .letters ? .numbers : .letters }
                .frame(width: 48)
            if let nextKeyboard { special("globe", action: nextKeyboard).frame(width: 44) }
            key("space") { if let edit = session.space() { apply(edit) } }
            special("return") { apply(session.returnKey()) }.frame(width: 76)
        }
    }

    private func row(_ letters: String) -> some View {
        HStack(spacing: 5) {
            ForEach(Array(letters), id: \.self) { letter in
                key(shift == .once ? letter.uppercased() : String(letter)) {
                    session.type(shift == .once ? letter.uppercased() : String(letter))
                    shift = .off
                }
            }
        }
    }

    private func symbols(_ characters: String) -> some View {
        HStack(spacing: 5) {
            ForEach(Array(characters), id: \.self) { character in
                key(String(character)) { session.symbol(String(character)).forEach(apply) }
            }
        }
    }

    private func key(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).font(.title3).frame(maxWidth: .infinity, minHeight: 42)
                .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 6))
                .foregroundStyle(.primary)
        }
        .buttonStyle(.plain)
    }

    /// A key drawn with a symbol when `label` is an SF Symbol name, else as text.
    private func special(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if UIImage(systemName: label) != nil { Image(systemName: label) } else { Text(label).font(.callout) }
            }
            .frame(maxWidth: .infinity, minHeight: 42)
            .background(Color(.systemGray3), in: RoundedRectangle(cornerRadius: 6))
            .foregroundStyle(.primary)
        }
        .buttonStyle(.plain)
    }
}

/// Delete, repeating while held (FR-003).
private struct DeleteKey: View {
    let apply: () -> Void
    @State private var repeating: Task<Void, Never>?

    var body: some View {
        Image(systemName: "delete.left")
            .frame(maxWidth: .infinity, minHeight: 42)
            .background(Color(.systemGray3), in: RoundedRectangle(cornerRadius: 6))
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard repeating == nil else { return }
                    apply()
                    repeating = Task {
                        try? await Task.sleep(for: .milliseconds(400))
                        while !Task.isCancelled {
                            apply()
                            try? await Task.sleep(for: .milliseconds(80))
                        }
                    }
                }
                .onEnded { _ in
                    repeating?.cancel()
                    repeating = nil
                })
    }
}
