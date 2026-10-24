# Tasks 002: Viewing Capture and Sharing

LiteracyKit tasks are test-first: the named tests are written and seen failing before the code.
The checks to automate are listed at the end of this file; `quickstart.md` holds only what needs the phone.

## Phase 1: Setup

- [x] Make the worktree: `git worktree add .worktrees/002-viewing-capture -b 002-viewing-capture`; symlink the gitignored build files from the main checkout (`git status --ignored`); run `swift test`, `xcodegen generate` and the `xcodebuild` build there before changing anything
- [X] Blocked until `004-keyboard-translate-and-capture` is merged to main (its migration must ship with the App Group entitlement, or the list would appear empty). Then rebase this branch onto main, so the entitlement, `StoreMigration` and `VocabularyStore.groupStoreURL` come from 004
- [X] Amend `.specify/memory/constitution.md` (owner approves; Sync Impact Report, next version after 004's 4.3.0): principle I keeps passages and crops from photos and shared content, not only screens, and full photos and PDF pages live in memory only like screenshots; principle V lists Viewing as a channel

## Phase 2: Foundation (blocks both stories)

- [X] After the rebase: a test that the share extension's store opener returns nothing when no group store file exists (it never creates one), then that opener beside `StoreMigration` in `Packages/LiteracyKit/Sources/LiteracyKit/Vocabulary/`; superseded work on a private-store move was dropped because 004 already has a verified move that also carries the crops folder
- [x] [P] `CaptureOriginTests` (titles Reading / Writing / Viewing; `screenshot` and `keyboard` raw values unchanged) then `CaptureOrigin.viewing`, `title`, `symbol` in `Vocabulary/VocabModels.swift`; use them in `App/ToLearn/EntryDetailView.swift` in place of the keyboard ternaries
- [x] [P] `UprightImageTests` (orientations 3 and 6 come out upright; long side capped at 3072 px; smaller images untouched; unreadable data → nil) then `Imaging/UprightImage.swift`; use it in `CaptureRouter.present(imageData:)` and in `TranslateScreenshotCardIntent.swift` (which decodes images itself) for screenshots too
- [x] Origin and mode through capture: `CollectorTests` and `CaptureSessionTests` (a session made with `.viewing` stores `.viewing` sightings) then `origin` on `Collector.occasions` and `CaptureSession`; `AppServices.captureSession(for:origin:)`
- [x] After the rebase, run the store-move check (your words survive the move: `StoreMigrationTests`, then install over the previous build with a seeded store on the simulator) before more UI work (`StoreMigrationTests` pass; `CaptureBehaviourFlowsUITests/test14` installs over a seeded earlier-schema store; still relevant after the merge)

## Phase 3: Story 1 Photograph text in the app (P1)

- [x] [P] [Story 1] `App/BottomBar/BottomBar.swift` and `PhotoButton.swift`: bar with the photo button centred and larger than any other control, laid out so buttons added beside it do not move it; camera icon or shutter by state
- [x] [P] [Story 1] `App/Camera/CameraModel.swift` (AVFoundation photo capture, permission), `CameraView.swift` (preview, close control), `CameraDeniedView.swift` (how to allow the camera); `NSCameraUsageDescription` in `project.yml`
- [x] [Story 1] `App/Capture/CaptureRouter.swift`: `.camera` state, `openCamera()`, `present(imageData:origin:)`; closing the camera or the translated view returns to `.none`
- [x] [Story 1] `RootView` in `App/LiteracyApp.swift`: the bar under To Learn and under the camera; the photo button opens the camera, then takes the photo; record the capture mode `camera`
- [x] [Story 1] Setup explains the camera (`App/Setup/SetupView.swift`); UI test for the bottom bar and Setup in `UITests/CaptureFlowsUITests.swift`
- [x] [Story 1] "Open Camera" App Intent and Shortcut (`App/Capture/OpenCameraIntent.swift`), Setup steps for it, floating glass bottom bar and polish of the camera and list; simulator check (`-uitest-intent`)
- [x] [Story 1] Camera zoom, continuous and tap focus (`App/Camera/CameraModel.swift`, `CameraView.swift`); simulator check (camera stand-in)
- [x] [Story 1] Run the camera, share and rotation checks (camera stand-in `-uitest-camera`, `simctl privacy`) (`ViewingFlowsUITests`; the camera stand-in is `-uitest-camera`; refused access is the stand-in's `-uitest-camera-access denied`, not `simctl privacy`, which the flows cannot run)

## Phase 4: Story 2 Share an image, PDF, text or link (P2)

- [x] [P] [Story 2] `TextPassagesTests` (split on line breaks; a passage over 200 characters splits after sentence-ending punctuation; passages with no learning-language text are dropped) then `Sharing/TextPassages.swift`
- [x] [P] [Story 2] `PDFPagesTests` (page count; renders a page at its size, reduced past the long-side limit, never enlarged; page out of range or not a PDF → nil) then `Imaging/PDFPages.swift`
- [x] [Story 2] `CaptureSource` (`.image`, `.text`): `CaptureSessionTests` and `CapturePipelineTests` (text passages are translated and collected with origin `screenshot`, no crop, translation recorded; report content has no original) then `Capture/CaptureSource.swift`, `CapturePipeline.updates(for:)`, session with an optional image, collector crop only with an image
- [x] [Story 2] `ShareIntakeTests` (images, PDFs, text and a link with page text are accepted; video, other files and a link with no page text are declined with a message; 11+ images or pages → first 10 and a skipped count; a mixed share keeps the supported items) then `Sharing/ShareIntake.swift`, `Sharing/ShareBatch.swift` (raw sources; one session per page on demand)
- [X] [Story 2] `App/Overlay/TranslatedScreenView.swift` takes a session and received time instead of `CaptureRouter.Capture`, lists each passage with its translation under it when the source is text, and can hide Report
- [X] [Story 2] Spike: a bare `Share` target that opens the existing group store (never creating it) and translates one fixed sentence; run it on the simulator from Photos with the translator stand-in. Apple's model inside an extension is not testable there: the extension must show "Translation isn't available" and keep the text if it fails (unit test), and the question is recorded in `research.md` R4 as an advisory phone note
- [X] [Story 2] `Share` target in `project.yml`: sources (`Share`, `App/Overlay`, `App/WordSheet`, `App/Speech`, `App/Languages`, `AppServices`, shared helpers), App Group entitlement, activation rule (images ≤ 10, files, text, web pages; not `TRUEPREDICATE`), page-text preprocessing script, embedded in the app; add `Share` to the folders `NoNetworkTests` scans (Stories 2, 3)
- [X] [Story 2] `Share/ShareViewController.swift`, `ShareView.swift` (paging, notices for skipped and declined items, "open literacy once" message when the group store does not exist yet, close), `PayloadLoader.swift` (item providers to `SharedPayload`; never saves a copy)
- [X] [Story 2] Extension telemetry to the group container's `Telemetry` folder with capture mode `share`; the app's `maintain` trims both folders; `tools/pull_telemetry.sh` also pulls it
- [X] [Story 2] Setup explains sharing (`App/Setup/SetupView.swift`, Story 1)
- [X] [Story 2] `tools/test.sh` (via `tools/check_stored_images.py`) also scans the group container


## Phase 5: Finish

- [X] Set each story's status and Open paragraph in `spec.md`, set its Status line, fix `docs/backlog.md` (remove the `share-sheet` entry) and `004-keyboard-translate-and-capture` (Story 1 built); run `tools/spec_coverage.py`
- [X] Grep for what this left unused (private-store fallback, `VocabularyStore.local` callers, ternaries, unused parameters, fixtures) and delete it; `swift test` passes; list the Sim and Unit checks still open
- [X] Merge the branch into main, then remove the worktree and branch (`git branch --merged main`)

## Checks still to automate

Each is a check written as a simulator flow, unit test or Mac run (stand-ins in `docs/testing.md`). Never mark one done without running it.

- [x] [Story 1] Simulator: With the camera stand-in: tap the photo button, then tap it again → The camera opens on the first tap, the button becomes a shutter, the second tap opens the translated view over the photo, words are collected; 2 taps. (needs `-uitest-camera`) (`ViewingFlowsUITests.test01`)
- [x] [Story 1] Simulator: With the camera stand-in: tap its close control; then take a photo and close the translated view → Closing the camera returns to To Learn; closing the translated view returns to the camera, without taking another photo by itself. (needs `-uitest-camera`) (`test02`)
- [x] [Story 1] Unit test: `UprightImageTests`: a drawn sign rotated by each orientation value, then recognized → Text is recognized and shown upright. (Sim half: camera stand-in with a rotated fixture) (unit: all eight orientations recognized; sim: `test03`, tags 6 and 3)
- [x] [Stories 1, 2] Unit test: `TextPassagesTests` with shared text; Sim: select text in Notes and share → Passages with translations, no crop; the sightings show "Reading". (unit: `TextPassagesTests`, `CaptureSessionTests`; sim: `test11` shares text through the real extension from the app's share host, not from Notes; the sighting reads "Reading")
- [x] [Stories 1, 3] Unit test: `CollectorTests`: a page of printed text → Passage, reading, translation and crop are kept; sightings show "Viewing".
- [x] [Story 1] Simulator: 5 camera-stand-in photos and 5 screenshots of the same drawn text, photo to translated view, translator latency fixed → Photos are ≤ 1 s slower on average. (relative, so it holds on the simulator) (`test08`: photos 1.42 s, screenshots 1.48 s on average)
- [ ] [Story 1] Mac: `ReferenceSetTests` style: 20 photographed pieces of printed text in `Fixtures/reference/` → ≥ 90% of readable words are collected. (needs the photos; not committed)
- [x] [Story 1] Simulator: `OpenCameraIntent.perform` (the "Translate Photo" Shortcut) from the Home Screen, from inside the app on To Learn, and while a capture is showing (`-uitest-intent open-camera`); the Action-button binding is a system setting the app does not own → The app opens on the camera each time, shows a 3, 2, 1 countdown, takes the photo (camera stand-in) and shows the translated view; no tap needed. (needs `-uitest-intent`) (`test05`; the intent only asks the router to open the camera, so there is no kit logic for a unit test; the countdown numbers are read on the cold start, the other two start from the camera opening)
- [x] [Story 1] Simulator: With the camera stand-in: pinch to zoom, tap on the text, then take the photo → Zoom follows the pinch and shows its level; a square marks the tapped point; the photo carries the preview's zoom and focus (unit test on the capture settings). (needs `-uitest-camera`; sharpness is a phone-only judgement, advisory) (`test04`; the stand-in records the zoom and focus point the photo was taken with)
- [x] [Stories 2, 3] Simulator: `simctl addmedia` a drawn photo; Photos → Share → literacy → The translated view shows in the sheet; the photo in Photos is unchanged. (share extension not built) (`test10`: the app's share host offers the file, not Photos; the file is byte-for-byte unchanged)
- [x] [Story 2] Unit test: `ShareIntakeTests` with 12 images → The first 10 are paged and a notice says 2 were skipped. (confirm the notice is asserted)
- [x] [Story 2] Unit test: `PDFPagesTests` with a generated 3-page PDF; Sim: share it from Files → Each page opens as a translated view, paged. (sim: `test12` through the share host, not Files)
- [x] [Story 2] Unit test: `ShareIntakeTests`: a page URL's text, a bare link → The page's text is translated; the bare link is declined with a message and nothing is loaded.
- [x] [Story 2] Unit test: `ShareIntakeTests`: an image with a video, a non-PDF file → The unsupported item is declined with a message; the image is still read.
- [x] [Story 3] Unit test: `NoNetworkTests`; the camera and share flows run with a translator that opens no connection → Both work and translate.
- [x] [Story 3] Simulator: Run `tools/test.sh sim` after a debug-loaded photo and a share → No stored image larger than a crop in the app or group container. (`tools/test.sh sim` runs `scan_images` (`tools/check_stored_images.py`) over the app, app group and share extension containers after `ViewingFlowsUITests`, which fails when it finds no stored image at all)
- [x] Simulator: With the camera stand-in refusing access, tap the photo button → A message explains how to allow it; nothing is collected. (`test06`)
- [ ] Phone note (advisory): `xcrun simctl privacy <udid> revoke camera` (or deny the system prompt), then tap the photo button → the same message through the real `AVCaptureDevice` permission path; nothing is collected. Not run: the simulator has no camera
- [x] Simulator: Share and photograph (camera stand-in) a drawn image with no learning-language text → The "language not detected" prompt; nothing collected. (`test07` and `test13`)
- [x] Simulator: Install the new build over the previous one with a seeded store (`-uitest-seed`); open the app; relaunch → Every earlier word and sighting is present both times; the old private store files are gone. (`StoreMigrationTests` cover the move; needs `-uitest-seed`) (`CaptureBehaviourFlowsUITests/test14`; "old files gone" is `StoreMigrationTests`)
- [x] Simulator: Install the new build, share a drawn photo before opening the app (share extension not built) → The sheet says to open literacy once and creates no store; after opening the app, every earlier word is present. (`test90`, with `-uitest-store hidden | restore`)
- [x] [Story 2] Share extension loads only what is shown (issue #16): stops reading after the 10-picture limit (`ShareIntake.load`), files memory-mapped not copied, PDFs past the limit opened for their page count only, off the main actor, one generic callback helper in `PayloadLoader` (`ShareIntakeTests`: 25 images load 10; 50-page PDF renders only pages 1-10 and only when shown; a 20-photo share reads 10 and decodes 10; a stuck item times out as too slow (see the next task) with no double resume; page 1 shows before the rest are read; sim: `test12b` (12-page PDF: "Read the first 10; skipped 2."), `test10-13`, `test90` unchanged)
- [x] [Story 2] An item still downloading gets 30 s (image, PDF) or 10 s (text, link); one that doesn't load in time is declined with "Couldn't load one item in time. If it's in iCloud, open it in Photos first, then share again.", not the unsupported-type message. Kit test in `ShareIntake` with a slow stand-in provider (bounded, no real waits). (`ShareIntakeTests`: `anItemThatNeverAnswers...`, `aPictureGetsTheLongerWait...`, `theDefaultWaits...`; `ShareIntake.Timeouts` is injected so the tests wait 50-600 ms; the extension picks the kind per provider in `PayloadLoader`)
