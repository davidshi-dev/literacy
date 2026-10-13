# Plan 002: Viewing Capture and Sharing

## Approach

Everything reuses `CaptureSession`, the translated view and the To Learn store; the new code is
three ways to feed them and one place to keep the list.

1. **Where the list lives.** The list moves into the App Group so the share extension can write to
   it. That move is `004-keyboard-translate-and-capture` Story 1 (`StoreMigration`, verified copy,
   crops included) and is built there; this plan builds on it once it is on main. The extension only
   opens a group store that already exists, so it can never hide an unmoved private store.
2. **One capture source type.** `CaptureSource` is `.image(CGImage)` or `.text(String)`.
   `CaptureSession` takes a source and an origin (`.screenshot`, `.viewing`). An image runs the
   existing pipeline; text skips recognition: `TextPassages` splits it into passages and the
   pipeline translates them (`CapturePipeline.updates(for:)` shares the translate step). The
   collector crops only when there is an image. `UprightImage` (ImageIO) turns photo, share and
   screenshot data into an upright, size-capped image, so orientation (Story 1) and the share
   memory ceiling are handled in one place.
3. **Camera and bottom bar.** `RootView` shows a `BottomBar` under the To Learn list and the
   camera. The bar's centre `PhotoButton` is a camera icon over the list and a shutter over the
   camera. `CameraModel` (AVFoundation `AVCapturePhotoOutput`, an adapter) returns photo data,
   `CaptureRouter.present` takes it like a screenshot, and closing returns to the list.
4. **Share extension.** A `Share` target reads what the sheet gives it into `SharedPayload`
   values (an adapter) and `ShareIntake` in LiteracyKit decides what happens: classify, cap at 10
   images or pages, decline the rest with a message. PDF pages come from `PDFPages` (Core
   Graphics). A `ShareBatch` holds raw sources and builds one `CaptureSession` per page, only for
   the page on screen, so ten photos never sit in memory at once. The extension shows the same
   `TranslatedScreenView` (its source folders are compiled into the extension target) with paging.

No dependency is added.

## Constitution Check

- I On-device: nothing captured or shared is sent anywhere; a shared link is never loaded (Story 2).
  The system's temporary copy of a shared file is read into memory and never copied into a
  container; `tools/check_stored_images.py` scans the group container too. Principle I needs a
  wording change so photos and shared text count as captures whose passages and crops are kept
  (task T-amend, owner approves). Pass once amended.
- II Apple frameworks: AVFoundation, ImageIO, Core Graphics PDF, Vision, Translation. Pass.
- III Shared core: sources, intake, passages, PDF pages, store location and origins are in
  LiteracyKit; the app and the extension are adapters. The store is in the App Group (004). Pass.
- IV Test-first: kit types get failing tests first; camera, extension, memory and offline checks
  are in `quickstart.md`. Pass.
- V One channel at a time: this spec is viewing plus the share entry point it needs; buttons for
  other features are not built, and the bar has only the photo button. Principle V's channel list
  gains Viewing in T-amend. Pass.

## Layout

- `Packages/LiteracyKit/Sources/LiteracyKit/`
  - `Capture/CaptureSource.swift`, `CaptureSession.swift` (source, origin), `Recognition/CapturePipeline.swift` (`updates(for:)`).
  - `Imaging/UprightImage.swift`, `Imaging/PDFPages.swift`, `Vocabulary/Collector.swift` (origin, optional crop).
  - `Sharing/ShareIntake.swift`, `ShareBatch.swift`, `TextPassages.swift`.
  - `CaptureOrigin.viewing` and `CaptureOrigin.title`/`symbol` (Reading, Writing, Viewing), replacing the ternary in `EntryDetailView`.
- `App/`
  - `Camera/`: `CameraModel`, `CameraView`, `CameraDeniedView`.
  - `BottomBar/`: `BottomBar`, `PhotoButton`.
  - `LiteracyApp.swift` (`RootView`): bar and camera states; `Capture/CaptureRouter.swift`: `.camera` state, `present(image:origin:)`.
  - `Overlay/TranslatedScreenView.swift`: takes a session, shows text passages when the source is text, hides Report in the extension.
  - `Setup/SetupView.swift`: camera and sharing steps (Story 1).
- `Share/`: `ShareViewController`, `ShareView` (paging, notices), `PayloadLoader` (item providers to payloads), `Info.plist`, page-text preprocessing script.
- `project.yml`: App Group entitlement on, `NSCameraUsageDescription`, the `Share` target sharing the app's screen sources.
- `tools/`: `check_stored_images.py` and `simulator_checks.sh` scan the group container; `pull_telemetry.sh` also pulls the group's `Telemetry` folder.
- `docs/LICENSES.md`: unchanged (no new data or dependency).
