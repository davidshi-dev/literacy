import AppIntents
import CoreGraphics
import Darwin
import ImageIO
import LiteracyKit
import os
import SwiftUI
import UniformTypeIdentifiers

/// SPIKE (backlog `return-to-source`): translates the screenshot without bringing literacy to the
/// front and shows the result as a card over the app the screenshot came from. The card appears
/// as soon as the text is read (crops, Chinese, pinyin) and fills in translations as they arrive
/// via `CaptureCardSnippetIntent.reload()`. Answers: does literacy keep running after the card is
/// shown. Words are not collected into To Learn yet.
struct TranslateScreenshotCardIntent: AppIntent {
    static let title: LocalizedStringResource = "Translate Screenshot (Card)"
    static let description = IntentDescription("Shows the translation as a card over the current app, without opening literacy.")
    static let supportedModes: IntentModes = .background

    @Parameter(title: "Screenshot", supportedContentTypes: [.image],
               inputConnectionBehavior: .connectToPreviousIntentResult)
    var screenshot: IntentFile

    static var parameterSummary: some ParameterSummary {
        Summary("Translate \(\.$screenshot) as a card")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ShowsSnippetIntent {
        let card = CaptureCard.shared
        guard let source = CGImageSourceCreateWithData(screenshot.data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            card.reset(.failed("Couldn't read that screenshot"))
            return .result(snippetIntent: CaptureCardSnippetIntent())
        }
        // Returns once the card has something to show; translation carries on afterwards.
        await card.start(image: image, languages: try LanguageSettings())
        return .result(snippetIntent: CaptureCardSnippetIntent())
    }
}

/// Redrawn by the system each time `reload()` is called, from `CaptureCard.shared`.
struct CaptureCardSnippetIntent: SnippetIntent {
    static let title: LocalizedStringResource = "Screenshot Translation"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult & ShowsSnippetView {
        let card = CaptureCard.shared
        return .result(view: CaptureCardView(result: card.outcome, rows: card.rows, stats: card.stats))
    }
}

/// The card's contents, shared between the capture that fills it and the snippet that draws it.
/// One capture at a time: a new screenshot replaces the previous one.
@MainActor
final class CaptureCard {
    static let shared = CaptureCard()

    private(set) var outcome = CaptureCardView.Outcome.translating
    private(set) var rows: [CaptureCardView.Row] = []
    private(set) var stats = ""
    private var steps: [String] = []
    private var run: Task<Void, Never>?

    func reset(_ outcome: CaptureCardView.Outcome) {
        run?.cancel()
        self.outcome = outcome
        rows = []
        stats = ""
        steps = []
    }

    /// Reads the screen, then returns as soon as the card can show the passages, leaving the
    /// translations to arrive in the background.
    func start(image: CGImage, languages: LanguageSettings) async {
        reset(.translating)
        let start = ContinuousClock.now
        let pipeline = CapturePipeline(language: languages.language, native: languages.native)
        let language = languages.language
        let telemetry = CaptureTelemetry(languagePairID: languages.pairID)
        telemetry.started(mode: "card", after: .now - start)
        let stepLog = OSAllocatedUnfairLock(initialState: [String]())

        await withCheckedContinuation { (shown: CheckedContinuation<Void, Never>) in
            var resumed = false
            func show() {
                guard !resumed else { return }
                resumed = true
                shown.resume()
            }
            run = Task {
                defer {
                    telemetry.pipelineFinished()
                    finish(start: start, stepLog: stepLog)
                    show()
                }
                do {
                    for try await update in pipeline.updates(
                        on: image,
                        onStep: { step in
                            telemetry.add(step)
                            stepLog.withLock { $0.append("\(step.name.rawValue) @\(step.atMs ?? -1)") }
                        },
                        onFirstTranslation: { at in
                            telemetry.firstTranslation(at: at)
                            stepLog.withLock { $0.append("first @\(at.milliseconds)") }
                        },
                        onError: { telemetry.record($1, stage: $0?.rawValue ?? "pipeline") }
                    ) {
                        switch update {
                        case .noLearnableText:
                            outcome = .noLearnableText
                        case .ready(let passages, let availability):
                            if rows.isEmpty {
                                // First result: untranslated passages. Crop and pinyin them, then show.
                                let occasions = await Task.detached(priority: .userInitiated) {
                                    Collector.occasions(for: passages, in: image, language: language)
                                }.value
                                rows = zip(passages, occasions).map { passage, occasion in
                                    CaptureCardView.Row(id: passage.id, crop: occasion.cropJPEG, text: passage.text,
                                                        reading: occasion.reading, translation: nil)
                                }
                                telemetry.add(TelemetryStep(.crop, .succeeded, at: telemetry.elapsed,
                                                            done: occasions.count { $0.cropJPEG != nil },
                                                            total: occasions.count, note: "card shown"))
                                stepLog.withLock { $0.append("shown @\(telemetry.elapsed.milliseconds)") }
                                outcome = .ready(availability)
                                show()
                            } else {
                                let translations = Dictionary(uniqueKeysWithValues: passages.compactMap { p in
                                    p.translation.map { (p.id, $0) }
                                })
                                for i in rows.indices { rows[i].translation = translations[rows[i].id] }
                                outcome = .ready(availability)
                                CaptureCardSnippetIntent.reload()
                            }
                        }
                    }
                } catch {
                    outcome = .failed(error.localizedDescription)
                }
            }
        }
    }

    private func finish(start: ContinuousClock.Instant, stepLog: OSAllocatedUnfairLock<[String]>) {
        if case .translating = outcome { outcome = .failed("No result") }
        stats = (stepLog.withLock { $0 } + [
            "total \((.now - start).milliseconds)ms", "\(Memory.footprintMB) MB used", "\(Memory.availableMB) MB left"
        ]).joined(separator: " · ")
        Logger(subsystem: "com.davidshi.literacy", category: "perf").notice("card \(self.stats, privacy: .public)")
        CaptureCardSnippetIntent.reload()
    }
}

/// The process's memory, for the spike's stats line.
private enum Memory {
    static var footprintMB: Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Int(info.phys_footprint / 1_048_576) : -1
    }

    static var availableMB: Int { os_proc_available_memory() / 1_048_576 }
}

struct CaptureCardView: View {
    enum Outcome {
        case translating
        case ready(TranslationAvailability)
        case noLearnableText
        case failed(String)
    }

    /// One passage: where it was on screen, the text, its pinyin and its translation.
    struct Row: Identifiable {
        let id: UUID
        let crop: Data?
        let text: String
        let reading: String?
        var translation: String?
    }

    let result: Outcome
    var rows: [Row] = []
    var stats: String?

    var body: some View {
        // No ScrollView: snippets are archived like widgets, which draw a ScrollView as a yellow
        // placeholder; the system scrolls a tall card itself.
        VStack(alignment: .leading, spacing: 16) {
            switch result {
            case .translating:
                ProgressView("Reading the screen…")
            case .ready(let availability):
                if availability == .downloadable {
                    Text("Language pack not downloaded — open literacy to download it.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                ForEach(rows) { row in
                    VStack(alignment: .leading, spacing: 4) {
                        if let crop = row.crop, let image = UIImage(data: crop) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: .infinity, maxHeight: 120, alignment: .leading)
                                .clipShape(.rect(cornerRadius: 4))
                        }
                        Text(row.text).font(.title3).fixedSize(horizontal: false, vertical: true)
                        if let reading = row.reading {
                            Text(reading).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Text(row.translation ?? "Translating…")
                            .font(.body)
                            .foregroundStyle(row.translation == nil ? .secondary : .primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            case .noLearnableText:
                Text("No text to learn on this screen").font(.headline)
            case .failed(let message):
                Label(message, systemImage: "exclamationmark.triangle").font(.headline)
            }
            if let stats, !stats.isEmpty {
                Text(stats).font(.caption2.monospaced()).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
    }
}
