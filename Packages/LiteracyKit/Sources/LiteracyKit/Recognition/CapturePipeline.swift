import CoreGraphics
import Foundation

/// Screenshot → recognized passages → native language. Streamed, so the view shows each line's translation as it arrives.
public struct CapturePipeline: Sendable {
    public enum Result: Equatable, Sendable {
        case noLearnableText
        case ready([Passage], translationAvailability: TranslationAvailability)
    }

    /// Where an unexpected error happened, for `onError`.
    public enum Stage: String, Sendable { case recognize, translate }

    private let recognizer: TextRecognizing
    private let translator: PassageTranslating

    public init(recognizer: TextRecognizing, translator: PassageTranslating) {
        self.recognizer = recognizer
        self.translator = translator
    }

    /// Vision + Apple Translation for a language pair. Translations already in `store`'s list
    /// and single-word glosses show without the engine.
    /// `engine` replaces Apple Translation, which does not run on the simulator (the app's UI tests pass a fake).
    /// `recognizing` wraps the Vision recognizer (the UI tests make the second read change a passage).
    public init(language: any LearningLanguage, native: Locale.Language, store: VocabularyStore,
                engine: PassageTranslating? = nil,
                recognizing: ((any TextRecognizing) -> any TextRecognizing)? = nil) {
        let nativeID = native.minimalIdentifier
        let engine = engine ?? AppleTranslator(source: language.locale, target: native, sampleText: language.sampleText)
        let vision = VisionTextRecognizer(language: language, native: native)
        self.init(recognizer: recognizing?(vision) ?? vision,
                  translator: LocalTranslations(
                    engine: engine,
                    stored: { texts in
                        (try? await store.translations(forPassages: texts, language: language.id, native: nativeID)) ?? [:]
                    },
                    gloss: { language.gloss(for: $0, native: native) },
                    sentences: { language.sentences(in: $0) }))
    }

    public func warmUp() async {
        await translator.warmUp()
    }

    /// Yields `.noLearnableText`, or `.ready` with the recognized passages when recognition and
    /// the picture filter finish. Then it yields one `.ready` per change: a translation received, or a passage
    /// whose text the re-read corrected (its old translation is cleared and the new text is translated).
    /// Nothing else gates the first `.ready`.
    /// `onStep` receives each step as it ends.
    /// `onError` receives the stage and error of an unexpected failure, once, just before the error is
    /// re-thrown. Closing the view cancels the stream, and with it the re-read and
    /// translation. That is reported as a cancelled step, never as an error.
    /// Translation is attempted even if the availability check says the pack is downloadable,
    /// because on device that check sometimes reports an installed pack as missing. Only a translator
    /// that throws `TranslationNotInstalled` makes the result `.downloadable`.
    /// `skippingTop` is the fraction of the image's height, from the top, that is not read (the status bar of a
    /// screenshot of this phone). Passage boxes stay relative to the whole image.
    public func updates(on image: CGImage, skippingTop: CGFloat = 0,
                        onStep: @escaping @Sendable (TelemetryStep) -> Void = { _ in },
                        onFirstShown: @escaping @Sendable (Duration) -> Void = { _ in },
                        onFirstTranslation: @escaping @Sendable (Duration) -> Void = { _ in },
                        onReread: @escaping @Sendable ([RereadRecord]) -> Void = { _ in },
                        onError: @escaping @Sendable (Stage?, Error) -> Void = { _, _ in })
        -> AsyncThrowingStream<Result, Error> {
        stream(onStep: onStep, onFirstTranslation: onFirstTranslation, onError: onError) { run in
            let (check, warm) = startEngine(run, onStep: onStep)
            defer { check.cancel(); warm.cancel() }
            let passages: [Passage]
            do {
                passages = try await readBelow(skippingTop, in: image)
            } catch {
                return run.fail(.recognize, .recognize, error)
            }
            onStep(TelemetryStep(.recognize, .succeeded, at: run.elapsed, took: run.elapsed, done: passages.count))
            guard show(passages, run, onFirstShown: onFirstShown) else { return }

            let screen = Screen(passages, run: run)
            let (changes, changed) = AsyncStream<Passage>.makeStream()
            await withTaskGroup(of: Void.self) { group in
                group.addTask {
                    await reread(passages, in: image, screen, run, changed: changed, onReread: onReread)
                }
                group.addTask {
                    for await passage in changes { await translate([passage], screen, run, warm: warm) }
                }
                group.addTask { await translateKept(screen, run, warm: warm, check: check) }
            }
            await finish(screen, run)
        }
    }

    private func readBelow(_ fraction: CGFloat, in image: CGImage) async throws -> [Passage] {
        let cut = Int((CGFloat(image.height) * fraction).rounded())
        guard cut > 0, cut < image.height,
              let rest = image.cropping(to: CGRect(x: 0, y: cut, width: image.width, height: image.height - cut))
        else { return try await recognizer.passages(in: image) }
        let top = CGFloat(cut) / CGFloat(image.height), scale = 1 - top
        return try await recognizer.passages(in: rest).map { passage in
            var moved = Passage(id: passage.id, text: passage.text,
                                boundingBox: CGRect(x: passage.boundingBox.minX, y: top + passage.boundingBox.minY * scale,
                                                    width: passage.boundingBox.width, height: passage.boundingBox.height * scale),
                                translation: passage.translation, confidence: passage.confidence,
                                relativeHeight: passage.relativeHeight)
            moved.rejection = passage.rejection
            return moved
        }
    }

    /// The same stream for passages that need no recognition or re-read, such as shared text. They show at once and translate like recognized ones.
    public func updates(for passages: [Passage],
                        onStep: @escaping @Sendable (TelemetryStep) -> Void = { _ in },
                        onFirstShown: @escaping @Sendable (Duration) -> Void = { _ in },
                        onFirstTranslation: @escaping @Sendable (Duration) -> Void = { _ in },
                        onError: @escaping @Sendable (Stage?, Error) -> Void = { _, _ in })
        -> AsyncThrowingStream<Result, Error> {
        stream(onStep: onStep, onFirstTranslation: onFirstTranslation, onError: onError) { run in
            let (check, warm) = startEngine(run, onStep: onStep)
            defer { check.cancel(); warm.cancel() }
            guard show(passages, run, onFirstShown: onFirstShown) else { return }
            let screen = Screen(passages, run: run)
            await translateKept(screen, run, warm: warm, check: check)
            await finish(screen, run)
        }
    }

    /// One result stream. `body` runs with the stream's callbacks and clock. The stream's end cancels it.
    private func stream(onStep: @escaping @Sendable (TelemetryStep) -> Void,
                        onFirstTranslation: @escaping @Sendable (Duration) -> Void,
                        onError: @escaping @Sendable (Stage?, Error) -> Void,
                        _ body: @escaping @Sendable (Run) async -> Void) -> AsyncThrowingStream<Result, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                await body(Run(continuation: continuation, onStep: onStep,
                               onFirstTranslation: onFirstTranslation, onError: onError))
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Shows the passages at once, or shows that there is nothing to learn, which ends the stream. Returns false if there were no passages.
    private func show(_ passages: [Passage], _ run: Run, onFirstShown: (Duration) -> Void) -> Bool {
        onFirstShown(run.elapsed)
        guard !passages.isEmpty else {
            run.onStep(TelemetryStep(.translate, .skipped))
            run.continuation.yield(.noLearnableText)
            run.continuation.finish()
            return false
        }
        run.continuation.yield(.ready(passages, translationAvailability: .installed))
        return true
    }

    /// The availability check (about 200 ms on device) and the engine warm-up (about 1 s). They start beside
    /// whatever produces the passages. Both return at once if already known.
    private func startEngine(_ run: Run, onStep: @escaping @Sendable (TelemetryStep) -> Void)
        -> (check: Task<(TranslationAvailability, Duration), Never>, warm: Task<Void, Never>) {
        let translator = translator
        let check = Task {
            let reported = await translator.availability()
            return (reported, run.elapsed)
        }
        let warm = Task {
            await translator.warmUp()
            onStep(TelemetryStep(.engine, .succeeded, at: run.elapsed, took: run.elapsed))
        }
        return (check, warm)
    }

    /// The translations of `sentences` for their sightings, by id: stored and dictionary ones at
    /// once, the engine for the rest. A sentence that cannot be translated is missing. Nothing throws.
    public func translations(of sentences: [Passage]) -> AsyncStream<(UUID, String)> {
        AsyncStream { continuation in
            let task = Task {
                let local = await translator.localTranslations(for: sentences)
                for item in local { continuation.yield((item.key, item.value)) }
                let rest = sentences.filter { local[$0.id] == nil }
                if !rest.isEmpty {
                    await translator.warmUp()
                    do {
                        for try await item in translator.translations(for: rest) { continuation.yield(item) }
                    } catch {}
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Translates passages already on screen, for example after the language pack downloads.
    /// Same results and callbacks as the translate part of `updates`.
    public func retranslate(_ passages: [Passage],
                            onStep: @escaping @Sendable (TelemetryStep) -> Void = { _ in },
                            onFirstTranslation: @escaping @Sendable (Duration) -> Void = { _ in },
                            onError: @escaping @Sendable (Stage?, Error) -> Void = { _, _ in })
        -> AsyncThrowingStream<Result, Error> {
        stream(onStep: onStep, onFirstTranslation: onFirstTranslation, onError: onError) { run in
            let screen = Screen(passages.map { var passage = $0; passage.translation = nil; return passage }, run: run)
            await screen.publish()
            await translateKept(screen, run, warm: nil, check: nil)
            await finish(screen, run)
        }
    }

    /// One stream's callbacks and clock.
    private struct Run: Sendable {
        let continuation: AsyncThrowingStream<Result, Error>.Continuation
        let onStep: @Sendable (TelemetryStep) -> Void
        let onFirstTranslation: @Sendable (Duration) -> Void
        let onError: @Sendable (Stage?, Error) -> Void
        let clock = ContinuousClock()
        let start = ContinuousClock.now

        var elapsed: Duration { clock.now - start }

        /// Reports a step that threw (as cancelled if the view went away) and ends the stream.
        func fail(_ stage: Stage, _ name: TelemetryStep.Name, _ error: Error, done: Int? = nil, total: Int? = nil) {
            if Task.isCancelled || error is CancellationError {
                onStep(TelemetryStep(name, .cancelled, at: elapsed, done: done, total: total))
            } else {
                onStep(TelemetryStep(name, .failed, at: elapsed, done: done, total: total,
                                     note: String(describing: type(of: error))))
                onError(stage, error)
            }
            continuation.finish(throwing: error)
        }
    }

    /// The passages as they are on screen. The re-read and translation change them together.
    /// Each change is published as one `.ready`.
    private actor Screen {
        enum End { case running, skipped, unsupported, notInstalled, failed(Error) }

        private(set) var passages: [Passage]
        private(set) var end = End.running
        private var availability = TranslationAvailability.installed
        private var index: [Passage.ID: Int]
        /// The text each passage was last sent to translate, so a correction is translated once.
        private var asked: [Passage.ID: String] = [:]
        private var translatedFirst = false
        private let run: Run
        /// When translation could start, for the translate step's duration.
        let began: Duration

        init(_ passages: [Passage], run: Run) {
            self.passages = passages
            self.run = run
            began = run.elapsed
            index = Dictionary(uniqueKeysWithValues: passages.enumerated().map { ($1.id, $0) })
        }

        var kept: [Passage] { passages.filter(\.isKept) }
        var translatedCount: Int { passages.count { $0.isKept && $0.translation != nil } }
        var accepting: Bool { if case .running = end { true } else { false } }

        func publish() {
            run.continuation.yield(.ready(passages, translationAvailability: availability))
        }

        /// `batch` as it reads now, minus passages whose current text is already being translated.
        /// A correction that lands before the engine is asked is translated once, not twice.
        func claim(_ batch: [Passage]) -> [Passage] {
            batch.compactMap { passage in
                guard let i = index[passage.id], passages[i].isKept, asked[passage.id] != passages[i].text else { return nil }
                asked[passage.id] = passages[i].text
                return passages[i]
            }
        }

        /// Stores translations found without the engine, one update for all of them. Each is of
        /// `texts[id]`. One whose passage was corrected since is dropped.
        func apply(_ local: [Passage.ID: String], of texts: [Passage.ID: String]) {
            var changed = false
            for (id, translation) in local {
                guard let i = index[id], texts[id] == passages[i].text else { continue }
                passages[i].translation = translation
                changed = true
            }
            guard changed else { return }
            noteTranslation()
            publish()
        }

        /// The re-read's corrected passage: its text replaces the old text and its translation is cleared.
        func replace(_ changed: Passage) {
            guard let i = index[changed.id] else { return }
            var passage = changed
            passage.translation = nil
            passages[i] = passage
            publish()
        }

        func finish(_ new: End, availability: TranslationAvailability? = nil) {
            guard accepting else { return }
            end = new
            if let availability {
                self.availability = availability
                publish()
            }
        }

        private func noteTranslation() {
            guard !translatedFirst else { return }
            translatedFirst = true
            run.onFirstTranslation(run.elapsed)
        }
    }

    /// The re-read. It runs beside translation, sends each corrected
    /// passage to `changed` to translate again, and reports what it did with every passage.
    private func reread(_ passages: [Passage], in image: CGImage, _ screen: Screen, _ run: Run,
                        changed: AsyncStream<Passage>.Continuation,
                        onReread: @Sendable ([RereadRecord]) -> Void) async {
        defer { changed.finish() }
        let started = run.elapsed
        var records: [Passage.ID: RereadRecord] = [:]
        await recognizer.reread(passages, in: image) { result in
            records[result.id] = result.record
            guard let passage = result.changed else { return }
            await screen.replace(passage)
            changed.yield(passage)
        }
        guard !records.isEmpty else { return }
        onReread(passages.compactMap { records[$0.id] })
        let attempted = records.values.count { $0.outcome != .notAttempted }
        guard attempted > 0 else { return }
        run.onStep(TelemetryStep(.reread, Task.isCancelled ? .cancelled : .succeeded, at: run.elapsed,
                                 took: run.elapsed - started, done: records.values.count { $0.outcome == .changed },
                                 total: attempted))
    }

    /// Translates the kept passages. Passages rejected as pictures show untranslated. Translations found without the engine come first.
    /// The engine gets only the other passages, in recognition order, after `warm` finishes.
    private func translateKept(_ screen: Screen, _ run: Run, warm: Task<Void, Never>?,
                               check: Task<(TranslationAvailability, Duration), Never>?) async {
        let kept = await screen.kept
        if let check {
            let (reported, took) = await check.value
            run.onStep(TelemetryStep(.availability, .succeeded, at: run.elapsed, took: took, note: reported.rawValue))
            if reported == .unsupported, !kept.isEmpty {
                return await screen.finish(.unsupported, availability: .unsupported)
            }
        }
        guard !kept.isEmpty else { return await screen.finish(.skipped) }
        await translate(kept, screen, run, warm: warm)
    }

    /// Translation of `batch`: stored and dictionary translations at once, the engine for the rest.
    private func translate(_ batch: [Passage], _ screen: Screen, _ run: Run, warm: Task<Void, Never>?) async {
        guard await screen.accepting else { return }
        let batch = await screen.claim(batch)
        let texts = Dictionary(uniqueKeysWithValues: batch.map { ($0.id, $0.text) })
        let local = await translator.localTranslations(for: batch)
        await screen.apply(local, of: texts)
        let rest = batch.filter { local[$0.id] == nil }
        guard !rest.isEmpty, await screen.accepting else { return }
        await warm?.value
        do {
            for try await (id, translation) in translator.translations(for: rest) {
                await screen.apply([id: translation], of: texts)
            }
        } catch is TranslationNotInstalled {
            await screen.finish(.notInstalled, availability: .downloadable)
        } catch {
            await screen.finish(.failed(error))
        }
    }

    /// Ends the stream when the re-read and every translation have ended, with the translate step.
    private func finish(_ screen: Screen, _ run: Run) async {
        let (done, total, took) = (await screen.translatedCount, await screen.kept.count, run.elapsed - screen.began)
        switch await screen.end {
        case .skipped:
            run.onStep(TelemetryStep(.translate, .skipped))
        case .unsupported:
            run.onStep(TelemetryStep(.translate, .failed, done: 0, total: total, note: "unsupported"))
        case .notInstalled:
            run.onStep(TelemetryStep(.translate, .failed, at: run.elapsed, took: took, done: done, total: total,
                                     note: "notInstalled"))
        case .failed(let error):
            return run.fail(.translate, .translate, error, done: done, total: total)
        case .running:
            let outcome: TelemetryStep.Outcome = Task.isCancelled ? .cancelled : done == total ? .succeeded : .partial
            run.onStep(TelemetryStep(.translate, outcome, at: run.elapsed, took: took, done: done, total: total))
        }
        run.continuation.finish()
    }
}
