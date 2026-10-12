# Checks

Run `tools/test.sh` (unit tests plus every simulator flow; `docs/testing.md`). Each story below lists its checks and whether they are automated yet. Nothing needs the phone: what the owner saw there is history, and phone checks are advisory.

The simulator has no camera, so the camera is a stand-in (`-uitest-camera <fixture>`, to build: it feeds a drawn photo, sideways or upside down, where `AVCaptureSession` would). Shares are driven from the simulator's own Photos, Notes, Safari and Files after `xcrun simctl addmedia`; permissions with `xcrun simctl privacy`.

Core logic is covered by `swift test` (`UprightImageTests`, `ShareIntakeTests`, `PDFPagesTests`, `TextPassagesTests`, `CaptureSessionTests`, `StoreLocationTests`, `CollectorTests`, `NoNetworkTests`).

## Story 1: Photograph text in the app and collect its words

- Automated (simulator): Open the app → To Learn has a floating translucent bottom bar whose centre button is a camera icon, larger than any other control. (CaptureFlowsUITests test16)
- Not automated (simulator): With the camera stand-in: tap the photo button, then tap it again → The camera opens on the first tap, the button becomes a shutter, the second tap opens the translated view over the photo, words are collected; 2 taps. (needs `-uitest-camera`)
- Not automated (simulator): With the camera stand-in: tap its close control; then take a photo and close the translated view → Closing the camera returns to To Learn; closing the translated view returns to the camera, without taking another photo by itself. (needs `-uitest-camera`)
- Not automated (unit test): `UprightImageTests`: a drawn sign rotated by each orientation value, then recognized → Text is recognized and shown upright. (Sim half: camera stand-in with a rotated fixture)
- Automated (simulator): Open Setup → It explains the camera and sharing. (camera only; sharing added with the share extension)
- Not automated (unit test): `TextPassagesTests` with shared text; Sim: select text in Notes and share → Passages with translations, no crop; the sightings show "Reading".
- Not automated (unit test): `CollectorTests`: a page of printed text → Passage, reading, translation and crop are kept; sightings show "Viewing".
- Not automated (simulator): 5 camera-stand-in photos and 5 screenshots of the same drawn text, photo to translated view, translator latency fixed → Photos are ≤ 1 s slower on average. (relative, so it holds on the simulator)
- Not automated (Mac): `ReferenceSetTests` style: 20 photographed pieces of printed text in `Fixtures/reference/` → ≥ 90% of readable words are collected. (needs the photos; not committed)
- Not automated (unit test + simulator): `OpenCameraIntent.perform` (the "Translate Photo" Shortcut) from the Home Screen, from inside the app on To Learn, and while a capture is showing (`-uitest-intent open-camera`); the Action-button binding is a system setting the app does not own → The app opens on the camera each time, shows a 3, 2, 1 countdown, takes the photo (camera stand-in) and shows the translated view; no tap needed. (needs `-uitest-intent`)
- Not automated (simulator): With the camera stand-in: pinch to zoom, tap on the text, then take the photo → Zoom follows the pinch and shows its level; a square marks the tapped point; the photo carries the preview's zoom and focus (unit test on the capture settings). (needs `-uitest-camera`; sharpness is a phone-only judgement, advisory)

## Story 2: Share an image, PDF, text or link into the app

- Not automated (simulator): `simctl addmedia` a drawn photo; Photos → Share → literacy → The translated view shows in the sheet; the photo in Photos is unchanged. (share extension not built)
- Not automated (unit test): `ShareIntakeTests` with 12 images → The first 10 are paged and a notice says 2 were skipped. (confirm the notice is asserted)
- Not automated (unit test): `PDFPagesTests` with a generated 3-page PDF; Sim: share it from Files → Each page opens as a translated view, paged.
- Not automated (unit test): `TextPassagesTests` with shared text; Sim: select text in Notes and share → Passages with translations, no crop; the sightings show "Reading".
- Not automated (unit test): `ShareIntakeTests`: a page URL's text, a bare link → The page's text is translated; the bare link is declined with a message and nothing is loaded.
- Not automated (unit test): `ShareIntakeTests`: an image with a video, a non-PDF file → The unsupported item is declined with a message; the image is still read.

## Story 3: Photos and shares stay private

- Not automated (simulator): `simctl addmedia` a drawn photo; Photos → Share → literacy → The translated view shows in the sheet; the photo in Photos is unchanged. (share extension not built)
- Not automated (unit test): `NoNetworkTests`; the camera and share flows run with a translator that opens no connection → Both work and translate.
- Not automated (unit test): `CollectorTests`: a page of printed text → Passage, reading, translation and crop are kept; sightings show "Viewing".
- Not automated (simulator): Run `tools/test.sh sim` after a debug-loaded photo and a share → No stored image larger than a crop in the app or group container.

## Edge cases and cross-cutting

- Not automated (simulator): `xcrun simctl privacy <udid> revoke camera`, then tap the photo button → A message explains how to allow it; nothing is collected.
- Not automated (simulator): Share and photograph (camera stand-in) a drawn image with no learning-language text → The "language not detected" prompt; nothing collected.

## Checks that belong to another spec

- Not automated (simulator): Install the new build over the previous one with a seeded store (`-uitest-seed`); open the app; relaunch → Every earlier word and sighting is present both times; the old private store files are gone. (`StoreMigrationTests` cover the move; needs `-uitest-seed`)
- Not automated (simulator): Install the new build, share a drawn photo before opening the app (share extension not built) → The sheet says to open literacy once and creates no store; after opening the app, every earlier word is present.
