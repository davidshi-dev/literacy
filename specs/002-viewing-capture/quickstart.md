# Checklist: Viewing Capture and Sharing

Every row is a Unit, Sim or Mac check; nothing needs the phone (`docs/testing.md`). The simulator has no camera,
so the camera is a stand-in (`-uitest-camera <fixture>`, to build: it feeds a drawn photo, sideways or upside down,
where `AVCaptureSession` would). Shares are driven from the simulator's own Photos, Notes, Safari and Files after
`xcrun simctl addmedia`; permissions with `xcrun simctl privacy`. `Open` means not automated yet.

Core logic is covered by `swift test` (`UprightImageTests`, `ShareIntakeTests`, `PDFPagesTests`,
`TextPassagesTests`, `CaptureSessionTests`, `StoreLocationTests`, `CollectorTests`, `NoNetworkTests`).

| # | Where | Check | Expected | Covers | Result |
|---|---|---|---|---|---|
| D1 | Sim | Install the new build over the previous one with a seeded store (`-uitest-seed`); open the app; relaunch | Every earlier word and sighting is present both times; the old private store files are gone | `004-keyboard-translate-and-capture` FR-020 | Open (`StoreMigrationTests` cover the move; needs `-uitest-seed`) |
| D2 | Sim | Open the app | To Learn has a floating translucent bottom bar whose centre button is a camera icon, larger than any other control | FR-012, FR-013 | Sim ✓ (CaptureFlowsUITests test16) |
| D3 | Sim | With the camera stand-in: tap the photo button, then tap it again | The camera opens on the first tap, the button becomes a shutter, the second tap opens the translated view over the photo, words are collected; 2 taps | FR-003, FR-013, FR-014, FR-002, SC-002, SC-003 | Open (needs `-uitest-camera`) |
| D4 | Sim | With the camera stand-in: tap its close control; then take a photo and close the translated view | Closing the camera returns to To Learn; closing the translated view returns to the camera, without taking another photo by itself | FR-015 | Open (needs `-uitest-camera`) |
| D5 | Sim | `xcrun simctl privacy <udid> revoke camera`, then tap the photo button | A message explains how to allow it; nothing is collected | Edge cases | Open |
| D6 | Unit | `UprightImageTests`: a drawn sign rotated by each orientation value, then recognized | Text is recognized and shown upright | FR-005 | Open (Sim half: camera stand-in with a rotated fixture) |
| D7 | Sim | Open Setup | It explains the camera and sharing | FR-004 | Sim ✓ (camera only; sharing added with the share extension) |
| D8 | Sim | `simctl addmedia` a drawn photo; Photos → Share → literacy | The translated view shows in the sheet; the photo in Photos is unchanged | FR-006, FR-010 | Open (share extension not built) |
| D9 | Unit | `ShareIntakeTests` with 12 images | The first 10 are paged and a notice says 2 were skipped | FR-007 | Open (confirm the notice is asserted) |
| D10 | Unit | `PDFPagesTests` with a generated 3-page PDF; Sim: share it from Files | Each page opens as a translated view, paged | FR-016 | Open |
| D11 | Unit | `TextPassagesTests` with shared text; Sim: select text in Notes and share | Passages with translations, no crop; the sightings show "Reading" | FR-017, FR-001 | Open |
| D12 | Unit | `ShareIntakeTests`: a page URL's text, a bare link | The page's text is translated; the bare link is declined with a message and nothing is loaded | FR-018, FR-008 | Open |
| D13 | Unit | `ShareIntakeTests`: an image with a video, a non-PDF file | The unsupported item is declined with a message; the image is still read | FR-008 | Open |
| D14 | Sim | Share and photograph (camera stand-in) a drawn image with no learning-language text | The "language not detected" prompt; nothing collected | Edge cases | Open |
| D15 | Sim | Share a drawn 12-megapixel image with the translator stand-in; XCTMemoryMetric on the extension process | The sheet is not killed for memory; peak recorded in `research.md` R4 | Edge cases | Open (the simulator has no memory kill: assert a ceiling) |
| D16 | Unit | `NoNetworkTests`; the camera and share flows run with a translator that opens no connection | Both work and translate | FR-011 | Open |
| D17 | Unit | `CollectorTests`: a page of printed text | Passage, reading, translation and crop are kept; sightings show "Viewing" | FR-001, FR-009 | Open |
| D18 | Sim | Run `tools/test.sh sim` after a debug-loaded photo and a share | No stored image larger than a crop in the app or group container | FR-009, SC-005 | Open |
| D19 | Sim | 5 camera-stand-in photos and 5 screenshots of the same drawn text, photo to translated view, translator latency fixed | Photos are ≤ 1 s slower on average | SC-001 | Open (relative, so it holds on the simulator) |
| D20 | Mac | `ReferenceSetTests` style: 20 photographed pieces of printed text in `Fixtures/reference/` | ≥ 90% of readable words are collected | SC-004 | Open (needs the photos; not committed) |
| D21 | Sim | Install the new build, share a drawn photo before opening the app (share extension not built) | The sheet says to open literacy once and creates no store; after opening the app, every earlier word is present | `004-keyboard-translate-and-capture` FR-020 | Open |
| D22 | Unit + Sim | `OpenCameraIntent.perform` (the "Translate Photo" Shortcut) from the Home Screen, from inside the app on To Learn, and while a capture is showing (`-uitest-intent open-camera`); the Action-button binding is a system setting the app does not own | The app opens on the camera each time, shows a 3, 2, 1 countdown, takes the photo (camera stand-in) and shows the translated view; no tap needed | FR-019, SC-003 | Open (needs `-uitest-intent`) |
| D23 | Sim | With the camera stand-in: pinch to zoom, tap on the text, then take the photo | Zoom follows the pinch and shows its level; a square marks the tapped point; the photo carries the preview's zoom and focus (unit test on the capture settings) | FR-020, FR-021 | Open (needs `-uitest-camera`; sharpness is a phone-only judgement, advisory) |
