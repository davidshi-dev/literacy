# Tasks 002: Viewing Capture and Sharing

LiteracyKit tasks are test-first: the named tests are written and seen failing before the code.
Checks D1–D21 (Unit, Sim, Mac; none needs the phone) are in `quickstart.md`.

## Phase 1: Setup

- [ ] T001 Make the worktree: `git worktree add .worktrees/002-viewing-capture -b 002-viewing-capture`; symlink the gitignored build files from the main checkout (`git status --ignored`); run `swift test`, `xcodegen generate` and the `xcodebuild` build there before changing anything
- [ ] T002 Enable the App Group entitlement in `project.yml`: cherry-pick `a0e7bbc` from `004-keyboard-translate-and-capture` (the same change), and delete the Personal Team comments it leaves behind
- [ ] T003 Amend `.specify/memory/constitution.md` (owner approves; Sync Impact Report, 4.2.0 → 4.3.0): principle I keeps passages and crops from photos and shared content, not only screens, and full photos and PDF pages live in memory only like screenshots; principle V lists Viewing as a channel

## Phase 2: Foundation (blocks both stories)

- [ ] T004 `StoreLocationTests` (only a private store exists → its store, `-wal` and `-shm` files are moved into the group and the private ones are gone; a group store exists → it is opened and the private files are untouched; a failed move leaves the private files and opens them) and the extension case (no group store and a private store exists → `StoreLocation.openExisting` returns nil and creates nothing) then `Packages/LiteracyKit/Sources/LiteracyKit/Storage/StoreLocation.swift`
- [ ] T005 Use `StoreLocation` in `App/AppServices.swift` `makeStore`, before the container opens; delete the Personal Team fallback path it replaces
- [ ] T006 [P] `CaptureOriginTests` (titles Reading / Writing / Viewing; `screenshot` and `keyboard` raw values unchanged) then `CaptureOrigin.viewing`, `title`, `symbol` in `Vocabulary/VocabModels.swift`; use them in `App/ToLearn/EntryDetailView.swift` in place of the keyboard ternaries
- [ ] T007 [P] `UprightImageTests` (orientations 3 and 6 come out upright; long side capped at 3072 px; smaller images untouched; unreadable data → nil) then `Imaging/UprightImage.swift`; use it in `CaptureRouter.present(imageData:)` and in `TranslateScreenshotCardIntent.swift` (which decodes images itself) for screenshots too
- [ ] T008 Origin and mode through capture: `CollectorTests` and `CaptureSessionTests` (a session made with `.viewing` stores `.viewing` sightings) then `origin` on `Collector.occasions` and `CaptureSession`; `AppServices.captureSession(for:origin:)`
- [ ] T009 Run D1 (your words survive the move: `StoreMigrationTests`, then install over the previous build with a seeded store on the simulator) before any UI work

## Phase 3: US1 Photograph text in the app (P1)

- [ ] T010 [P] [US1] `App/BottomBar/BottomBar.swift` and `PhotoButton.swift`: bar with the photo button centred and larger than any other control, laid out so buttons added beside it do not move it (FR-012); camera icon or shutter by state (FR-013)
- [ ] T011 [P] [US1] `App/Camera/CameraModel.swift` (AVFoundation photo capture, permission), `CameraView.swift` (preview, close control), `CameraDeniedView.swift` (how to allow the camera); `NSCameraUsageDescription` in `project.yml`
- [ ] T012 [US1] `App/Capture/CaptureRouter.swift`: `.camera` state, `openCamera()`, `present(imageData:origin:)`; closing the camera or the translated view returns to `.none` (FR-014, FR-015)
- [ ] T013 [US1] `RootView` in `App/LiteracyApp.swift`: the bar under To Learn and under the camera; the photo button opens the camera, then takes the photo; record the capture mode `camera`
- [ ] T014 [US1] Setup explains the camera (`App/Setup/SetupView.swift`, FR-004); UI test for D2 and D7 in `UITests/CaptureFlowsUITests.swift`
- [ ] T015 [US1] Run D3–D6, D17, D19, D20 (camera stand-in `-uitest-camera`, `simctl privacy`); note results in `quickstart.md`

## Phase 4: US2 Share an image, PDF, text or link (P2)

- [ ] T016 [P] [US2] `TextPassagesTests` (split on line breaks; a passage over 200 characters splits after sentence-ending punctuation; passages with no learning-language text are dropped) then `Sharing/TextPassages.swift`
- [ ] T017 [P] [US2] `PDFPagesTests` (renders pages; stops at 10 and reports the rest; long side capped at 3072 px; not a PDF → nil) then `Imaging/PDFPages.swift`
- [ ] T018 [US2] `CaptureSource` (`.image`, `.text`): `CaptureSessionTests` and `CapturePipelineTests` (text passages are translated and collected with origin `screenshot`, no crop, translation recorded; report content has no original) then `Capture/CaptureSource.swift`, `CapturePipeline.updates(for:)`, session with an optional image, collector crop only with an image
- [ ] T019 [US2] `ShareIntakeTests` (images, PDFs, text and a link with page text are accepted; video, other files and a link with no page text are declined with a message; 11+ images or pages → first 10 and a skipped count; a mixed share keeps the supported items) then `Sharing/ShareIntake.swift`, `Sharing/ShareBatch.swift` (raw sources; one session per page on demand)
- [ ] T020 [US2] `App/Overlay/TranslatedScreenView.swift` takes a session and received time instead of `CaptureRouter.Capture`, lists each passage with its translation under it when the source is text, and can hide Report
- [ ] T021 [US2] Spike: a bare `Share` target that opens the existing group store (never creating it) and translates one fixed sentence; run it on the simulator from Photos with the translator stand-in. Apple's model inside an extension is not testable there: the extension must show "Translation isn't available" and keep the text if it fails (unit test), and the question is recorded in `research.md` R4 as an advisory phone note
- [ ] T022 [US2] `Share` target in `project.yml`: sources (`Share`, `App/Overlay`, `App/WordSheet`, `App/Speech`, `App/Languages`, `AppServices`, shared helpers), App Group entitlement, activation rule (images ≤ 10, files, text, web pages; not `TRUEPREDICATE`), page-text preprocessing script, embedded in the app; add `Share` to the folders `NoNetworkTests` scans (FR-011, FR-018)
- [ ] T023 [US2] `Share/ShareViewController.swift`, `ShareView.swift` (paging, notices for skipped and declined items, "open literacy once" message when the group store does not exist yet, close), `PayloadLoader.swift` (item providers to `SharedPayload`; never saves a copy)
- [ ] T024 [US2] Extension telemetry to the group container's `Telemetry` folder with capture mode `share`; the app's `maintain` trims both folders; `tools/pull_telemetry.sh` also pulls it
- [ ] T025 [US2] Setup explains sharing (`App/Setup/SetupView.swift`, FR-004)
- [ ] T026 [US2] `tools/simulator_checks.sh` and `tools/check_stored_images.py` also scan the group container (D18)
- [ ] T027 [US2] Run D8–D16 on the simulator; record the extension's peak memory (XCTMemoryMetric) in `research.md` R4

## Phase 5: Finish

- [ ] T028 Set the Status column of every FR and SC in `spec.md`, set its Status line, fix `docs/backlog.md` (remove the `share-sheet` entry) and `004-keyboard-translate-and-capture` (FR-020 built); run `tools/spec_coverage.py`
- [ ] T029 Grep for what this left unused (private-store fallback, `VocabularyStore.local` callers, ternaries, unused parameters, fixtures) and delete it; `swift test` passes; list the Sim and Unit checks still open
- [ ] T030 Merge the branch into main, then remove the worktree and branch (`git branch --merged main`)
