# Research 002: Viewing Capture and Sharing

Decisions in force. Numbers marked *to measure* are set here and checked on the simulator (quickstart).

- **R1 Camera.** A custom AVFoundation session (`AVCapturePhotoOutput`) with a preview, not the
  system camera sheet: the bottom bar's photo button has to be the shutter (FR-013), and the
  system sheet has its own. Rejected: `UIImagePickerController` (own shutter and buttons).
- **R2 Share extension UI.** A share extension hosts SwiftUI in the sheet. It cannot depend on
  the app target, so the `Share` target compiles the same screen sources (`App/Overlay`,
  `App/WordSheet`, `App/Speech`, `App/Languages`, `AppServices`) instead of a second copy.
  Rejected: an extension that opens the main app (no supported hand-off, and the image would still
  need a shared place to sit).
- **R3 Activation rule.** A specific rule (images, files, text, web pages), not `TRUEPREDICATE`,
  which App Store review rejects. Consequence: a share of only video or only unsupported items
  does not list the app; a share that mixes supported and unsupported items, or a file that is not
  a PDF, is listed and declined with a message (FR-008).
- **R4 Memory.** The extension has ~120 MB with the dictionary, translation model and Vision
  loaded. Every image is downsampled on load to 3072 px on the long side *to measure*; the batch
  keeps raw sources and only the page on screen has a decoded image and session. Going back to a
  page re-runs it cheaply: its passages are already stored (`001` FR-040) and their translations
  reused (`001` FR-041).
- **R5 Store move.** Same schema, so the move is a file move, not a row copy: the store, its
  `-wal` and `-shm` files are moved together before the container opens, and only when no group
  store exists. A failed move leaves the old files in place and the app opens the old store,
  retrying next launch. The extension never creates the store: with no group store it opens
  nothing and tells the user to open literacy once, so it cannot hide an unmoved private store.
- **R6 Origins.** `CaptureOrigin` stores strings; adding `viewing` needs no schema change. The
  display names follow the spec: `screenshot` shows as Reading, `keyboard` as Writing, `viewing`
  as Viewing. Shared text and links use `screenshot`.
- **R7 Telemetry and reports from the extension.** The extension writes telemetry to the group
  container's `Telemetry` folder (the store already takes a folder), and `pull_telemetry.sh` pulls
  it too, so `007-telemetry-logging` FR-001 holds. It offers no Report button: reports live in the
  app container, and a report filed from the sheet would never be pulled. Capture modes recorded
  are `camera` and `share`.
- **R8 Text passages.** Shared text is split on line breaks; a passage over 200 characters is
  split after sentence-ending punctuation; passages with no learning-language text are dropped
  (`LearningLanguage.containsLearnableText`), as the recognizer does. No crop; the view lists each
  passage with its translation under it.
- **R9 Links.** Safari's JavaScript preprocessing hands the extension the page's visible text; a
  URL from any other app has no text and is declined (FR-018). Nothing is fetched.
- **R10 PDF.** Pages render with Core Graphics at up to the same pixel cap as images. Only the
  first 10 pages are read.
