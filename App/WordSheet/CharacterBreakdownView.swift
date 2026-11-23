import LiteracyKit
import SwiftUI

/// What each character of a word is built from (022 Story 1): its parts in their places, each with its meaning, that it
/// hints at the sound, or that it is shape only. Tapping a part lists the other To Learn words that contain it. Shows
/// nothing for a language without breakdowns. The lookup runs off the main actor.
struct CharacterBreakdownView: View {
    let word: String
    let services: AppServices
    typealias Found = [(character: String, breakdown: CharacterBreakdown?, line: String?)]
    /// Word detail: the rows were loaded off the main actor before the detail showed (`load`), so they are in place on
    /// its first frame; the hook is written only when its button is tapped.
    var inDetail: Bool { preloaded != nil }
    private let preloaded: Found?
    @State private var characters: Found
    @State private var partToList: PartToList?
    @State private var showingParts = false

    init(word: String, services: AppServices, preloaded: Found? = nil) {
        self.word = word
        self.services = services
        self.preloaded = preloaded
        _characters = State(initialValue: preloaded ?? [])
    }

    /// The lookup, always off the main actor.
    static func load(_ word: String, _ language: any LearningLanguage) async -> Found {
        await Task.detached {
            #if DEBUG
            dispatchPrecondition(condition: .notOnQueue(.main))
            #endif
            return (language.breakdown(of: word) ?? []).map { ($0.character, $0.breakdown, language.breakdownLine(of: $0.character)) }
        }.value
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(characters.enumerated()), id: \.offset) { _, found in
                if let breakdown = found.breakdown {
                    BreakdownRow(character: found.character, breakdown: breakdown, line: found.line, services: services, hookOnTap: inDetail) { part in
                        partToList = PartToList(part: part)
                    }
                } else {
                    // One Text, so no element carries the character alone (the word's own row does).
                    (Text(found.character).font(.title2) + Text("  No breakdown known").font(.subheadline).foregroundColor(.secondary))
                    .accessibilityLabel("\(found.character), No breakdown known")
                    .accessibilityIdentifier("breakdown-none-\(found.character)")
                }
            }
            if characters.contains(where: { $0.breakdown != nil }) {
                Button("All parts") { showingParts = true }
                    .frame(minHeight: 44)
                    .accessibilityHint("Lists the most common parts of characters")
                    .accessibilityIdentifier("breakdown-all-parts")
            }
        }
        .task(id: word) {
            if !inDetail { characters = await Self.load(word, services.languages.language) }
        }
        .sheet(isPresented: $showingParts) { PartsListView(services: services) }
        .sheet(item: $partToList) { item in
            PartWordsView(partToList: item.part, shown: word, services: services)
        }
    }

    private struct PartToList: Identifiable {
        let part: CharacterBreakdown.Part
        var id: String { part.part }
    }
}

private struct BreakdownRow: View {
    let character: String
    let breakdown: CharacterBreakdown
    let line: String?
    let services: AppServices
    let hookOnTap: Bool
    let onPart: (CharacterBreakdown.Part) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(character).font(.title2)
                .accessibilityLabel("\(character), made of \(breakdown.parts.count) parts")
                .accessibilityIdentifier("breakdown-\(character)")
            ForEach(Array(breakdown.parts.enumerated()), id: \.offset) { index, part in
                Button { onPart(part) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(part.part).font(.title3)
                        Text(Self.place(index, of: breakdown.parts.count, layout: breakdown.layout)).font(.caption)
                            .foregroundStyle(.secondary)
                        Text(Self.role(of: part)).font(.subheadline).foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(part.part), \(Self.place(index, of: breakdown.parts.count, layout: breakdown.layout)), \(Self.role(of: part))")
                .accessibilityHint("Lists your To Learn words that contain this part")
                .accessibilityIdentifier("breakdown-part-\(part.part)")
            }
            if let line {
                Text(line).font(.subheadline)
                    .accessibilityLabel("In short: \(line)")
                    .accessibilityIdentifier("breakdown-line-\(character)")
            }
            HookView(character: character, services: services, onTap: hookOnTap)
        }
    }

    /// Where the part sits. Repeats and locks (`other`) have no named places.
    static func place(_ index: Int, of count: Int, layout: CharacterBreakdown.Layout) -> String {
        switch layout {
        case .leftRight: index == 0 ? "left" : index == count - 1 ? "right" : "middle"
        case .topBottom: index == 0 ? "top" : index == count - 1 ? "bottom" : "middle"
        case .enclosing: index == 0 ? "outside" : "inside"
        case .other: "part \(index + 1)"
        }
    }

    static func role(of part: CharacterBreakdown.Part) -> String {
        switch part.role {
        case .sound: part.reading.map { "hints at the sound, \($0)" } ?? "hints at the sound"
        case .meaning: part.gloss.map { "means \($0)" } ?? "shape only"
        case .shape: "shape only"
        }
    }
}

/// The other To Learn words that contain a part, from the kit's `PartIndex`.
private struct PartWordsView: View {
    let partToList: CharacterBreakdown.Part
    private var part: String { partToList.part }
    let shown: String
    let services: AppServices
    @Environment(\.dismiss) private var dismiss
    @State private var words: [String]?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            List {
                if failed {
                    Text("Couldn't load the words that contain \(part)").foregroundStyle(.secondary)
                        .accessibilityIdentifier("part-words-failed")
                } else if let words {
                    if words.isEmpty {
                        Text("No other To Learn words contain \(part)").foregroundStyle(.secondary)
                            .accessibilityIdentifier("part-words-empty")
                    }
                    ForEach(words, id: \.self) { word in
                        Text(word).font(.title3).accessibilityIdentifier("part-word-\(word)")
                    }
                } else {
                    ProgressView()
                }
            }
            .accessibilityIdentifier("part-words")
            .navigationTitle("Words with \(part)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .task {
            let index = PartIndex(store: services.store, language: services.languages.language,
                                  native: services.languages.native.minimalIdentifier)
            do { words = try await index.words(containing: partToList, except: shown) } catch { failed = true }
        }
    }
}

/// The memory hook under a character's line (022 Story 2). Written off the main actor the first time the character is
/// viewed, then kept; the breakdown and the line above it never wait for it.
private struct HookView: View {
    let character: String
    let services: AppServices
    /// Word detail: nothing is written or shown until "Show memory hook" is tapped (the 3 s target counts from the tap).
    let onTap: Bool
    private enum Phase: Equatable { case collapsed, writing, shown(StoredHook), writeYourOwn, editing(from: StoredHook?) }
    @State private var phase: Phase
    @State private var draft = ""
    @State private var failed = false
    @State private var newHookFailed = false
    @State private var confirmingNew = false

    init(character: String, services: AppServices, onTap: Bool) {
        self.character = character
        self.services = services
        self.onTap = onTap
        _phase = State(initialValue: onTap ? .collapsed : .writing)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch phase {
            case .collapsed:
                action("Show memory hook", "hook-show-\(character)", hint: "Shows the memory hook, or writes one") {
                    phase = .writing
                    Task { await load() }
                }
            case .writing:
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Writing a hook").font(.footnote).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("hook-writing-\(character)")
            case .shown(let hook):
                Text(hook.text).font(.callout)
                    .accessibilityLabel("Hook for \(character): \(hook.text)")
                    .accessibilityIdentifier("hook-text-\(character)")
                if newHookFailed {
                    Text("A new hook couldn't be written. Your hook is kept.").font(.footnote).foregroundStyle(.secondary)
                        .accessibilityIdentifier("hook-new-failed-\(character)")
                }
                HStack {
                    action("New hook", "hook-new-\(character)", hint: "Asks the model for a new hook. This replaces the current one.") {
                        if hook.isEdited { confirmingNew = true } else { Task { await newHook(keeping: hook) } }
                    }
                    action("Edit", "hook-edit-\(character)", hint: "Change the hook's words") { start(editing: hook) }
                }
            case .writeYourOwn:
                Text("No hook could be written for \(character)").font(.footnote).foregroundStyle(.secondary)
                    .accessibilityIdentifier("hook-none-\(character)")
                HStack {
                    action("Write your own", "hook-own-\(character)", hint: "Type a hook for this character") { start(editing: nil) }
                    action("New hook", "hook-new-\(character)", hint: "Asks the model again") { Task { await newHook(keeping: nil) } }
                }
            case .editing(let original):
                TextField("Your hook for \(character)", text: $draft, axis: .vertical)
                    .textFieldStyle(.roundedBorder).lineLimit(1...4)
                    .accessibilityIdentifier("hook-field-\(character)")
                if isBlank {
                    Text("Write something to save").font(.footnote).foregroundStyle(.secondary)
                        .accessibilityIdentifier("hook-save-why-\(character)")
                }
                if failed {
                    Text("Couldn't save the hook").font(.footnote).foregroundStyle(.red)
                        .accessibilityIdentifier("hook-save-failed-\(character)")
                }
                HStack {
                    Button("Save") { Task { await save() } }
                        .buttonStyle(.borderedProminent).frame(minHeight: 44).disabled(isBlank)
                        .accessibilityHint(isBlank ? "Disabled: write something first" : "Keeps your hook")
                        .accessibilityIdentifier("hook-save-\(character)")
                    action("Cancel", "hook-cancel-\(character)", hint: "Discards your changes") { phase = original.map(Phase.shown) ?? .writeYourOwn }
                }
            }
        }
        .task(id: character) { if !onTap { await load() } }
        .alert("Replace your hook?", isPresented: $confirmingNew) {
            Button("Replace", role: .destructive) {
                if case .shown(let hook) = phase { Task { await newHook(keeping: hook) } }
            }
            Button("Keep mine", role: .cancel) {}
        } message: {
            Text("A new hook replaces the one you wrote.")
        }
    }

    private var isBlank: Bool { draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func action(_ title: String, _ id: String, hint: String, _ run: @escaping () -> Void) -> some View {
        Button(title, action: run).buttonStyle(.bordered).frame(minHeight: 44)
            .accessibilityHint(hint).accessibilityIdentifier(id)
    }

    private func start(editing hook: StoredHook?) {
        draft = hook?.text ?? ""
        failed = false
        phase = .editing(from: hook)
    }

    private func show(_ state: HookState?) {
        switch state {
        case .hook(let hook): phase = .shown(hook)
        case .writeYourOwn, nil: phase = .writeYourOwn
        }
    }

    /// Off the main actor, and the view's task cancellation reaches the call (#146: a closed sheet drops its queued writes).
    private func offMain<T: Sendable>(_ work: @escaping @Sendable () async throws -> T) async throws -> T {
        let task = Task.detached(priority: .userInitiated) { try await work() }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    private func load() async {
        let hooks = services.characterHooks, character = character
        let state = try? await offMain { try await hooks.hook(for: character) }
        show(state ?? .writeYourOwn)
    }

    /// Asks for a new hook. If none comes (a refusal, a timeout, an error), the hook that was shown stays, with a note.
    private func newHook(keeping kept: StoredHook?) async {
        phase = .writing
        newHookFailed = false
        let hooks = services.characterHooks, character = character
        let state = try? await offMain { try await hooks.newHook(for: character) }
        if case .hook(let hook)? = state { phase = .shown(hook) }
        else if let kept { phase = .shown(kept); newHookFailed = true }
        else { phase = .writeYourOwn }
    }

    private func save() async {
        let hooks = services.characterHooks, character = character, text = draft
        do {
            let saved = try await Task.detached { try await hooks.saveEdit(text, for: character) }.value
            if saved { newHookFailed = false; phase = .shown(StoredHook(text: text.trimmingCharacters(in: .whitespacesAndNewlines), isEdited: true)) }
        } catch { failed = true }
    }
}
