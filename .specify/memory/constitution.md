# literacy Constitution

## Core Principles

### I. On-Device & Private by Default

- Captured content (screenshots, recognized text, translations) MUST be processed on-device.
  No captured content may be sent to a network service.
- Full screenshots and their translated renderings MUST live in memory only and MUST be
  discarded when the user leaves the view. They are never written to disk or Photos.
  Sole exception: the user explicitly attaches the current screen to an in-app feedback
  report (off by default). That image stays in the app container and is deleted once the
  report is pulled to the development Mac.
- Only what the user explicitly saves is persisted: the word, its source sentence, and a
  cropped image of the source region.

Rationale: screenshots routinely contain private messages; the product is trustworthy only if
nothing leaves the device and nothing is kept that the user did not choose to keep.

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
- Behaviour that cannot be unit-tested (Shortcuts trigger, language-pack download, overlay
  layout) MUST have a written manual verification checklist in the feature's plan, executed
  on a physical iPhone before the feature is called done.

Rationale: the pipeline's correctness lives in the core; device-only behaviour still needs an
explicit, repeatable check rather than an assumption.

### V. Simplicity & One Channel at a Time

- Each capture channel (screenshot translate, keyboard, watch listening) and the learning phase
  is its own spec → plan → tasks → implement cycle.
- Build only what the current spec requires (YAGNI). Hooks for future features are limited to
  data-model fields and package boundaries, never speculative UI or services.

Rationale: small, finished increments beat a broad unfinished platform.

## Platform & Licensing Constraints

- Minimum deployment target: iOS 26. Primary test device: the owner's iPhone.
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
- A feature is done only when its unit tests pass from the command line and its manual device
  checklist has been executed.

## Governance

- This constitution supersedes other practices for this repository. Plans MUST include a
  Constitution Check that confirms compliance or justifies each deviation.
- Amendments are made by editing this file with a Sync Impact Report and the owner's approval.
- Versioning: MAJOR for removed or redefined principles, MINOR for added principles or
  materially expanded guidance, PATCH for clarifications.

**Version**: 1.1.0 | **Ratified**: 2026-09-28 | **Last Amended**: 2026-09-28
