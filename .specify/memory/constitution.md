# literacy Constitution

<!--
Sync Impact Report (5.2.0 → 5.3.0, 2026-10-31, owner-approved, 017-daily-word)
- Principle I: every word of the hour shown becomes a To Learn entry with one word-of-the-hour sighting
  holding its example sentence; it is the first way into the list that is not a capture. Nothing leaves
  the device.
- Templates: none need changes. Specs citing it: 017-daily-word (see a new word every hour at a glance).

Sync Impact Report (5.1.0 → 5.2.0, 2026-10-12, owner-approved, 006-error-and-feature-reports)
- Principle I: what the user voluntarily submits (a bug, feature or word report, with its capture)
  may also be filed as an issue in the owner's private source repository. The rest of principle I
  holds: nothing captured leaves the device unless the user chooses to submit it.
- Templates: none need changes. Specs citing it: 006-error-and-feature-reports Story 3.

Sync Impact Report (5.0.0 → 5.1.0, 2026-10-12, owner-approved, 002-viewing-capture)
- Principle I: photos, shared images and PDF pages are held to the same rule as screenshots (memory only,
  never written to disk or Photos), and a sighting from them keeps its passage text and a cropped image like
  a screen sighting. A sighting from shared text or a page's text keeps the passage text and no image.
- Principle V: Viewing (the in-app camera and the share sheet) is a capture channel.
- Templates: none need changes. Specs citing it: 002-viewing-capture (photos and shares stay private; shared text).

Sync Impact Report (4.5.0 → 5.0.0, 2026-10-12, owner-approved, test-speed)
- Principle IV: no behaviour is verified only on a physical iPhone. What the simulator lacks is stood in
  for behind the protocol the code depends on (docs/testing.md); the manual device checklist is
  advisory, never a condition of done. Development Workflow: done = unit tests and simulator flows
  pass from the command line (`tools/test.sh`).
- Templates: speckit-specify's "Checks run where they can" updated. Specs' open Phone rows no longer
  gate; each gets a Unit/Sim check when its spec is next touched.

Sync Impact Report (4.4.0 → 4.5.0, 2026-10-07, owner-approved, 004-keyboard-translate-and-capture)
- Principle I: the keyboard also keeps learned choices: the text a user chose from the pinyin
  candidates and the letters typed for it, with a count and last-used time. It exists only to rank
  the user's own choices first, stays on-device, and the user can clear it. Nothing else typed
  is persisted. Words typed this way are not collected into To Learn.
- Templates: none need changes. Specs citing it: 004-keyboard-translate-and-capture (the keyboard learns my choices).

Sync Impact Report (4.3.0 → 4.4.0, 2026-10-07, owner-approved, 009-capture-card)
- Added principle VI, Fewest Taps: every action takes the least taps possible. Prompted by the
  capture card, where cancelling led to a second close button.
- Templates: none need changes. Future plans' Constitution Check must count taps for each flow.

Sync Impact Report (4.2.0 → 4.3.0, 2026-09-30, owner-approved, 004-keyboard-translate-and-capture)
- Principle I: a keyboard sighting keeps the text typed and the text inserted (with its reading); it
  kept only the typed text. The inserted text is what the user chose, and it is the example the To
  Learn list shows for the word. Nothing else typed is persisted.
- Templates: none need changes. Specs citing it: 004-keyboard-translate-and-capture (hold space to look a word up; nothing typed leaves the phone).

Sync Impact Report (4.1.0 → 4.2.0, 2026-09-30, owner-approved, 006-error-and-feature-reports)
- Principle I: a report the user files (bug, feature or word) always carries the capture showing:
  the translated view, the original screenshot and the recognized passages with translations and
  word breakdowns. The form lists what is attached; the user can no longer remove items (4.1.0
  allowed removing the screen). Filing is voluntary and the report exists to be as detailed as
  possible, so this is the sole exception to keeping captured content on-device.
- Templates: none need changes. Specs citing removal: 006-error-and-feature-reports (report a bug or idea from any screen),
  008-recognition-quality.

Sync Impact Report (4.0.0 → 4.1.0, 2026-09-29, owner-approved, 008-recognition-quality word reports)
- Principle I: a report filed while a capture is showing carries that screen automatically (the
  user can remove it before saving), matching 006-error-and-feature-reports (report a bug or idea from any screen); it was "explicitly attached, off by
  default". Deleted once delivered (pulled or sent), per 006-error-and-feature-reports (reports reach the owner).
- Templates: none need changes.

Sync Impact Report (3.0.0 → 4.0.0, 2026-09-29, owner-approved, docs/vision.md)
- Principle I redefined: accounts, a server and payments may exist once a spec adds them. Only
  what that spec names may leave the device. Captured content and word lists still never do.
- Principle II unchanged (iOS only until a spec adds a platform).
- Templates: none need changes now. Future plans' Constitution Check must list what each feature sends.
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
  keeps its passage text and a cropped image of the passage region; a shared-text sighting keeps its
  passage text only; a keyboard sighting keeps only the
  text typed to produce the word and the text inserted for it. The keyboard also keeps learned
  choices (the text chosen from the pinyin candidates, the letters typed for it, a count and the
  last-used time) to rank them first; they stay on-device and the user can clear them. Every word of
  the hour shown on the widgets becomes a To Learn entry with one word-of-the-hour sighting holding its
  example sentence. Nothing else captured or typed is persisted.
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

**Version**: 5.3.0 | **Ratified**: 2026-09-28 | **Last Amended**: 2026-10-31
