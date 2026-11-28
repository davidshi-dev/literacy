# literacy Constitution

<!--
Sync Impact Report (5.4.0 → 5.5.0, 2026-11-28, owner-approved, 013-conversation-practice)
- Principle I: a word the user adds during a conversation or from its summary becomes a To Learn entry with one
  conversation sighting holding the tutor's sentence it was used in. Nothing else of a conversation is kept.
- Templates: none need changes. Specs citing it: 013-conversation-practice (Story 3, decisions).
(Earlier Sync Impact Reports: git history of this file.)
-->

## Core Principles

### I. On-Device & Private by Default

- Captured content (screenshots, recognized text, translations) MUST be processed and kept
  on-device, and deleted within a reasonable, stated time. The To Learn list (words, sightings,
  passages, crops, typed text) also stays on-device.
- Data may leave the device only in these categories, sent to the owner's own server or a
  payment provider once a spec adds them: telemetry and bug/feature reports (which may also be
  filed as issues in the owner's private source repository); account identity;
  competition activity (entries, scores, answers to server-provided questions); payment
  references. Each spec MUST list exactly what it sends, and anything not listed stays on-device.
- Accounts are for features that need other people or money. Gathering and local learning MUST
  work without an account. Deleting an account MUST delete its server-side data.
- Full screenshots, photos, shared images and PDF pages, and their translated renderings, MUST live in memory only and are never
  written to disk or Photos. They MUST be discarded when the user leaves the view, when the
  next capture replaces them, or when the time limit set by the feature showing them passes,
  whichever comes first. Sole exception: a report the user files while a capture is showing
  (bug, feature or word) always carries that capture, because filing is voluntary and the report
  must be as detailed as possible: the translated view, the original screenshot, and every
  recognized passage with its translation and word breakdown. The form MUST list what is
  attached; the user cannot remove items. The attached data stays in the app container until the
  report is delivered (pulled to the development Mac, or sent to the owner's server and filed as
  an issue in the owner's private source repository), then is deleted from the phone. Anything
  the user voluntarily submits this way is exempt from keeping captured content on-device;
  nothing else leaves the device this way.
- Words are collected automatically, and only words are persisted: every dictionary word
  recognized on a translated screen, and every word inserted with the literacy keyboard,
  becomes a To Learn entry with one sighting per occurrence. A screen, photo or shared-page sighting
  keeps its passage text, a cropped image of the passage region and the passage's picture-filter numbers; a shared-text sighting keeps its
  passage text only; a keyboard sighting keeps only the
  text typed to produce the word and the text inserted for it. The keyboard also keeps learned
  choices (the text chosen from the pinyin candidates, the letters typed for it, a count and the
  last-used time) to rank them first; they stay on-device and the user can clear them. Every word of
  the hour shown on the widgets becomes a To Learn entry with one word-of-the-hour sighting holding its
  example sentence. A word the user adds during a conversation or from its summary becomes a To Learn entry with one
  conversation sighting holding the tutor's sentence it was used in. Nothing else captured, typed or
  spoken is persisted.
- Users MUST be able to delete any entry together with all its sightings.

Rationale: screenshots routinely contain private messages; the product is trustworthy only if
nothing leaves the device and full screens are never kept. The owner accepts keeping passage
text and small crops, private ones included, on-device in exchange for zero-effort collection
(v2.0.0). Owner decision 2026-09-29: privacy means everything captured
stays on-device and is deleted in a reasonable timeframe; telemetry and bug/feature reports are
the exception (v3.0.0, 009-capture-card). Owner decision 2026-09-29: accounts and a server
will eventually be needed for competitions and payments; the line stays at private content, which
never leaves the device (v4.0.0, docs/vision.md). Owner decision 2026-09-30: a report the user
chooses to file is voluntary disclosure and always carries the whole capture, so the owner can
diagnose it (v4.2.0, 006-error-and-feature-reports). Owner decision 2026-10-12: voluntary
submissions may be filed as issues in the owner's private repository, captures included (v5.2.0,
006-error-and-feature-reports).

### II. iOS Native, Apple Frameworks First

- The app is Swift + SwiftUI, iOS only. Web and other platforms are out of scope until a spec
  explicitly adds them.
- System frameworks (Vision, Translation, NaturalLanguage, AppIntents, SwiftData) MUST be
  preferred over third-party dependencies. A third-party dependency requires a written reason
  in the feature's plan.

Rationale: system frameworks are free, on-device, maintained by Apple, and carry no licensing
risk for App Store release.

### III. Shared Core Library (LiteracyKit)

- Domain logic (dictionary lookup, segmentation, vocabulary storage) MUST live in the
  `LiteracyKit` Swift package, free of UI code, so app extensions (e.g., a future keyboard)
  can link it unchanged.
- The vocabulary store MUST live in an App Group container shared by the app and its
  extensions.
- UI targets depend on LiteracyKit; LiteracyKit never depends on a UI target.

Rationale: every capture channel (screenshot, keyboard, later others) feeds one "to learn"
dictionary; one library keeps them consistent.

### IV. Test-First for Core Logic (NON-NEGOTIABLE)

- LiteracyKit code MUST be written test-first: failing test → implementation → refactor.
- LiteracyKit tests MUST run from the command line without a device.
- Every behaviour MUST be checkable without a physical iPhone: by a unit test, or by a simulator
  flow (`tools/test.sh`). An OS service the simulator lacks (Apple Translation, voices, the Action
  button's screenshot) MUST sit behind a protocol the code depends on, with a stand-in the app's
  DEBUG builds can select (`App/Testing/UITestProfile.swift`). The thin adapter to the real service
  is the only code left unchecked.
- A manual phone checklist MAY exist for what only a person can judge (feel, haptics, translation
  quality). It is advisory: never a condition of done, and never reported as passed unless run.

Rationale: a check that needs the phone is run rarely, late and by one person, so regressions hide
behind it. Stand-ins keep the real screens and pipeline under test on every change.

### V. Simplicity & One Channel at a Time

- Each capture channel (screenshot translate, viewing, keyboard, watch listening) and the learning phase
  is its own spec → plan → tasks → implement cycle.
- Build only what the current spec requires (YAGNI). Hooks for future features are limited to
  data-model fields and package boundaries, never speculative UI or services.

Rationale: small, finished increments beat a broad unfinished platform.

### VI. Fewest Taps

- Every action MUST take the least taps possible. Dismissing ends in one tap with no second
  sheet or confirmation, and each choice (close, open, undo) is reachable in one tap from where
  the user is.
- A spec's flows MUST count their taps, and a plan's Constitution Check MUST confirm none can be
  removed.

Rationale: the capture happens while the owner is reading something else; every extra tap or
sheet is time taken from that (owner decision 2026-10-07, 009-capture-card).

## Platform & Licensing Constraints

- Minimum deployment target: iOS 26. Automated checks run on the simulator; the owner's iPhone is
  the primary device for advisory notes.
- Development uses a paid Apple Developer Program membership (required for App Groups and for
  builds that do not expire after 7 days).
- Distribution is personal first, App Store eventually. No decision may block App Store
  release: every bundled dataset and dependency MUST have a licence compatible with commercial
  distribution, recorded in `docs/LICENSES.md`.
- CC-CEDICT (CC BY-SA 4.0) is the bundled dictionary; the app MUST display its attribution.
- Initial target language pair: Simplified Chinese → English. Language-specific logic stays
  behind LiteracyKit interfaces so other pairs remain possible, but no other pair is built
  until specified.

## Development Workflow

- Spec Kit flow is mandatory: constitution → specify → (clarify) → plan → tasks → implement.
- No implementation code is written before the owner approves the feature spec.
- Work happens on a feature branch per spec; commits are small and describe why.
- A feature is done when its unit tests and simulator flows pass from the command line
  (`tools/test.sh`) and every behaviour in its spec is covered by one of them.

## Governance

- This constitution supersedes other practices for this repository. Plans MUST include a
  Constitution Check that confirms compliance or justifies each deviation.
- Amendments are made by editing this file with a Sync Impact Report and the owner's approval.
- Versioning: MAJOR for removed or redefined principles, MINOR for added principles or
  materially expanded guidance, PATCH for clarifications.

**Version**: 5.5.0 | **Ratified**: 2026-09-28 | **Last Amended**: 2026-11-28
