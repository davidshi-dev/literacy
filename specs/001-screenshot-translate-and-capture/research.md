# Research: Screenshot Translate & Save to "To Learn"

APIs below were verified against the installed iPhoneOS 27.0 SDK (Xcode 27.0) swiftinterfaces on
2026-09-28, not recalled from memory.

## R1. Getting the screenshot into the app

- **Decision**: An App Intent `TranslateScreenshotIntent` with an `IntentFile` parameter (image
  content types) and `supportedModes = .foreground`. The user's Shortcut is two actions:
  *Take Screenshot* → *Translate Screenshot (literacy)*, bound to the Action button or Back Tap.
  `perform()` runs in the app process and hands the image bytes to an in-memory `CaptureRouter`,
  which presents the translated view. An `AppShortcutsProvider` exposes the action to Shortcuts.
- **Rationale**: `openAppWhenRun` is deprecated in iOS 26 in favour of `supportedModes`; running
  in the foreground app process means the image never needs to touch disk (FR-006).
- **Alternatives considered**: share extension (3–4 taps, rejected by owner); URL scheme with
  base64 payload (size limits, image in URL); App Group file handoff (writes screenshot to disk,
  violates FR-006).
- **Risk**: whether *Take Screenshot* run from the Action button captures the underlying app
  rather than a Shortcuts UI. **First task is a device spike to confirm this.**
- **Setup limitation**: a multi-step Shortcut cannot be installed programmatically. v1 setup gives
  step-by-step instructions plus a deep link to Shortcuts; an iCloud share link can be added
  before App Store release.

## R2. Text recognition

- **Decision**: Vision's Swift `RecognizeTextRequest`, `recognitionLevel = .accurate`,
  `recognitionLanguages = [zh-Hans, en-US]`, `usesLanguageCorrection = true`. Each observation
  (a line) that contains at least one Han character becomes a `Passage` with its normalized
  bounding box.
- **Rationale**: on-device, supports Simplified Chinese, returns per-line boxes suited to overlay;
  chat bubbles and UI labels (the dominant screenshot content) are mostly single lines.
- **Alternatives considered**: `RecognizeDocumentsRequest` (iOS 26, paragraph structure) — better
  for long wrapped paragraphs but heavier and less predictable on UI screenshots. Kept as a
  fallback if the reference set (SC-002) shows line fragments translate poorly.
- **Note**: Vision boxes are normalized with a bottom-left origin; conversion to image/view space
  is a pure function in LiteracyKit and unit-tested.

## R3. Translation

- **Decision**: `TranslationSession(installedSource: zh-Hans, target: en)` (iOS 26+), translating
  all passages in one `translations(from:)` batch. `LanguageAvailability().status(from:to:)`
  decides whether the pack is `.installed`. When it is not, the overlay shows the original with a
  banner, and Setup uses SwiftUI's `.translationTask` to trigger the system download prompt.
- **Rationale**: the iOS 26 initializer works outside SwiftUI, so translation can live in
  LiteracyKit behind a protocol; batching keeps SC-001 (< 3 s).
- **Alternatives considered**: `.translationTask`-only (ties translation to a view lifecycle);
  `Strategy.lowLatency` (iOS 26.4) — adopt if SC-001 is missed.
- **Testing**: behind a `PassageTranslator` protocol; unit tests use a fake. A real-translation
  test runs only when the pack is installed on the Mac (skipped otherwise).

## R4. Word segmentation

- **Decision**: `NLTokenizer(unit: .word)` with language `.simplifiedChinese`, then drop tokens
  without Han characters. If a multi-character token is not in the dictionary, re-split it by
  greedy longest match against the dictionary (falling back to single characters).
- **Rationale**: system tokenizer handles most words; the dictionary fallback catches tokenizer
  output that has no definition. Merge/split corrections (FR-009) are pure functions over the
  token list.
- **Alternatives considered**: dictionary-only max-match (worse segmentation, rejected in
  brainstorming); on-device language model (deferred; see spec assumptions).

## R5. Bundled dictionary

- **Decision**: CC-CEDICT compiled by `tools/build_dict.py` into a read-only SQLite file
  (`cedict.sqlite`) bundled as a LiteracyKit resource and **committed to git** with the CC-CEDICT
  release date recorded. Table `entries(simplified, traditional, pinyin, pinyin_plain,
  definitions)` indexed on `simplified`. Accessed through the system `SQLite3` module.
- **Rationale**: offline, deterministic, no runtime dependency; committing the output means
  builds and tests never need the network. CC BY-SA 4.0 permits commercial use with attribution
  and share-alike of the dictionary data (recorded in `docs/LICENSES.md`; attribution in
  Settings, FR-020).
- **Alternatives considered**: generating at build time (network in the build); FTS5 English
  index (not needed until the keyboard spec; the keyboard spec extends the build script).
- **Multiple readings**: one simplified form can have several readings (行 xíng / háng). Lookup
  returns all readings; the word sheet shows the first, the entry stores all.

## R6. Storage

- **Decision**: SwiftData with `ModelConfiguration(groupContainer: .identifier(appGroupID))`.
  `VocabEntry.simplified` is `@Attribute(.unique)`; crops use `@Attribute(.externalStorage)`.
  No CloudKit in v1.
- **Rationale**: App Group container satisfies constitution III and FR-017 (keyboard later).
  Unique key enforces FR-012 at the store level.
- **Caveat recorded for later**: CloudKit sync does not support unique constraints; adding sync
  will need a migration that enforces uniqueness in code.

## R7. Crops

- **Decision**: crop the passage's bounding box from the in-memory screenshot with 8 pt padding,
  scale to max 600 px on the long side, encode JPEG quality 0.7. Done at save time only.
- **Rationale**: small (~20–60 KB), enough to recognise context; the full screenshot is never
  persisted (FR-006, SC-005).

## R8. Project tooling

- **Decision**: XcodeGen (`project.yml`, already installed) generates the Xcode project; the
  generated `.xcodeproj` is gitignored. LiteracyKit is a local Swift package supporting iOS 26 and
  macOS 26 so `swift test` runs on the Mac with no simulator (constitution IV).
- **Rationale**: readable, diffable project definition; dev-time tool only, not an app
  dependency.
- **Alternatives considered**: hand-maintained `.xcodeproj` (merge-hostile), Tuist (heavier).

## R9. Testing on device

- Translation language packs and the Action button require a physical iPhone. The Translation
  framework is not relied on in the simulator. Device checks are listed in `quickstart.md`.

## Early measurements (2026-09-28, simulator/Mac)

- **Recognition** on a zh.wikipedia screenshot (iPhone simulator, 1206×2622): every Chinese line
  found with well-aligned boxes, including mixed Chinese/Latin lines and small captions; 4/4 on a
  hand-labelled sample.
- **Segmentation** of 北京烤鸭，是源自中国北京的一道全鸭菜式 → 北京 · 烤鸭 · 是 · 源自 · 中国 · 北京 ·
  的 · 一 · 道 · 全 · 鸭 · 菜式. Differences from hand labels (北京烤鸭, 一道) are defensible splits;
  SC-004 needs the owner's reference labels before it means anything.
- **Translation** not yet measured: the Mac and simulator lack the zh-Hans pack.

## Translation latency (2026-09-28, iPhone 15 Pro Max, debug build)

Benchmark (App/Setup/TranslationBenchmark.swift), short sentence unless noted:

| Case | Time |
|---|---|
| New session, 1st call after launch | 1.27–1.41 s (model load) |
| Same session, 2nd call / another new session | 0.33–0.44 s |
| Low-latency strategy (iOS 26.4) | 0.40–0.59 s (no gain) |
| 10 lines, one batch | 2.85–2.96 s (≈ 290 ms/line, sequential) |
| 10 lines joined by newlines, one call | 2.36 s (order preserved; only ~20% faster) |
| 10 lines over 2 / 3 parallel sessions | 2.35 / 2.42 s (engine largely serial) |

**Root cause**: cost is proportional to text, ~290 ms per line, processed serially, plus a
~1 s model load per app launch. Session reuse, low-latency strategy, joining and parallelism
give ≤ 20%.

**Decision**: warm the model at launch (AppServices) and stream translations line by line
(CapturePipeline.updates). Measured on a 12-line screenshot, cold launch: first English at
1.1–1.5 s after the screenshot arrives (was ~4.1 s), all lines at 4.4–4.7 s. SC-001 ("fully
shown < 3 s") is not met for 12+ lines; the screen is usable from ~1.3 s. (An earlier note
attributed ~4 s to the Shortcut; that came from comparing two different measurements and was
wrong — no Shortcut delay has been measured.)
