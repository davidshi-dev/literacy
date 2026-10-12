# Spec 002: Viewing Capture and Sharing

**Status**: Implemented · camera, bottom bar, zoom/focus, the Translate Photo Shortcut and the share extension are built; the Sim checks in `quickstart.md` that are not automated yet are open. **Depends on**: 001-screenshot-translate-and-capture (translated view and the
collection rules), 005-language-selection, 004-keyboard-translate-and-capture FR-020 (the list in shared storage, for sharing).

Viewing is the capture channel for printed text in the world. The user photographs text with the
app's own camera, or shares an existing photo to the app, and sees it translated in place like a
screenshot. The app also takes anything else worth reading from a share sheet: PDFs, text and
links. Every word is collected under the capture rules.

**Decisions** (owner): content comes in two ways, the app's own camera and the share sheet. The
share sheet accepts images, PDFs, text and links; there is no in-app photo library picker. The main screen is the To Learn list. Its bottom bar has the photo button at the center, the
bar's primary button; buttons for later features join the bar around it. The photo button is
also the shutter: one tap opens the camera, the next takes the photo. A capture trigger outside
the app (a Shortcut, so the phone's Action button) opens the camera too. Existing photos come in only by
sharing from Photos or any other app; the app never browses the photo library itself. Shared
images and PDF pages are Viewing; shared text and links are Reading.

## User Stories

- **US1 (P1) Photograph text in the app and collect its words**: FR-001–FR-005, FR-009–FR-015, FR-019–FR-021.
- **US2 (P2) Share an image, PDF, text or link into the app**: FR-006–FR-008, FR-016–FR-018.

## Edge Cases

- Cancelling the camera opens and collects nothing; refusing camera permission shows how to allow it.
- Blurry, dim, handwritten or angled photo → only text recognized with confidence is collected.
- Huge photo or dense page → still opens; the summary counts every passage.
- A photo too big for the share sheet's memory is reduced before recognition, never refused.
- A share with no learning-language text → the "language not detected" prompt; nothing is collected.
- Very long shared text or a long PDF → still opens; only the first 10 PDF pages are read (FR-007).

## Requirements

- **FR-001**: Viewing is a capture origin; sightings from photos, shared images and PDF pages show
  as "Viewing", and sightings from shared text and links show as "Reading".
- **FR-002**: Photos and everything shared are collected under the capture rules and follow the chosen language pair.
- **FR-003**: The app has a camera capture that takes a photo and opens its translated view.
- **FR-012**: The To Learn screen has a floating, translucent bottom bar, not an edge-to-edge strip;
  its center button is the photo button, drawn as the primary control, and it stays centered as other
  buttons are added to the bar.
- **FR-013**: With the camera closed the photo button shows a camera icon and one tap opens the
  camera; with it open the same button shows a shutter and one tap takes the photo.
- **FR-014**: A taken photo opens its translated view automatically, over the photo.
- **FR-015**: The camera has a close control that leaves without taking a photo; closing the
  camera returns to the To Learn screen, and closing the translated view of a taken photo returns to the camera, ready for the next photo.
- **FR-020**: The camera zooms by pinching, and shows the zoom level while it is not 1×.
- **FR-021**: The camera focuses continuously, favouring near subjects such as printed text, and
  refocuses where the user taps, showing where.
- **FR-004**: Setup explains the camera, how to open it from a capture trigger and, once it exists, sharing.
- **FR-019**: A capture trigger outside the app opens the app on the camera, which counts down 3, 2, 1 on screen and then takes the photo by itself,
  whatever the app was showing, and then shows its translated view.
- **FR-005**: Photos are recognized upright however the device was held.
- **FR-006**: The app appears in the share sheet of Photos and of any other app that shares
  images, PDFs, text or links, and shows the translated view there.
- **FR-007**: Up to 10 images or PDF pages per share, paged; beyond that the first 10 are processed
  and a notice says the rest were skipped.
- **FR-008**: Videos are not accepted: the share sheet does not offer the app for a share of only videos. Other
  unsupported items (other file types, a link with no page text) are declined with a message, alongside any
  supported items in the same share; the original is never changed.
- **FR-009**: Viewing sightings keep passage text, reading, translation and crop; the full photo or
  page and its rendering are never persisted (nor saved to the photo library) and are discarded on
  leaving the view.
- **FR-010**: The app never modifies or deletes photos, files or text in the photo library or the
  source app.
- **FR-011**: A captured or shared image, PDF, text or link never leaves the device.
- **FR-016**: Each PDF page is read like a photo.
- **FR-017**: Shared text is one or more passages, translated and shown in the same view, with no
  crop; its sightings keep passage text, reading and translation.
- **FR-018**: A shared link is read as the page text the sharing app supplies; the app never
  loads the link itself.

## Success Criteria

- **SC-001**: Photo → translated view ≤ 1 s slower than a screenshot of comparable text.
- **SC-002**: 100% of a photo's, PDF page's or shared text's recognized dictionary words are collected with no further taps.
- **SC-003**: From the To Learn screen, capturing a sign takes 2 taps of the photo button; from a
  capture trigger, no taps.
- **SC-004**: ≥ 90% of readable words collected across 20 indoor photos of printed text in the
  learning language.
- **SC-005**: Storage holds no full photo or page after any Viewing capture.

## Status of requirements

Met: verified by a passed unit test or simulator check. Built: implemented; its check in `quickstart.md` is not automated yet.

| ID | Status |
|---|---|
| FR-001, FR-002, FR-009, FR-010, FR-014, FR-015 | Built (D3, D4, D8, D11, D17) |
| FR-003, FR-012, FR-013 | Met (simulator flow `test16_photoButtonAndSetup`) |
| FR-004 | Built (D7; the sharing text is not checked yet) |
| FR-005 | Met (`UprightImageTests`) |
| FR-006 | Built (D8) |
| FR-007, FR-008, FR-016, FR-017, FR-018 | Met (`ShareIntakeTests`, `PDFPagesTests`, `TextPassagesTests`); the extension end to end is Built (D9–D13) |
| FR-011 | Met (`NoNetworkTests` scans app, keyboard, share extension and kit) |
| FR-019 | Built (D22) |
| FR-020, FR-021 | Built (D23) |
| SC-001 | Unmeasured (D19) |
| SC-002 | Met (`CaptureSessionTests`, text and viewing origin) |
| SC-003 | Built (D3, D22) |
| SC-004 | Unmeasured (D20) |
| SC-005 | Met (`tools/test.sh` stored-image check over the app and group containers) |

## Assumptions

- Out of scope: sharing video or other file types, loading links, live camera overlay, an in-app
  photo library picker, filtering by channel.
- The bottom bar's other buttons, and whether the To Learn list is one of them, belong to the
  specs that add them.
- Constitution principle I must list Viewing sightings as persistable, and principle V the channel.

## Platform Notes (iOS)

- Capture trigger: a "Translate Photo" App Intent (a system limitation: a Shortcut cannot use the camera without the app on screen), offered as a Shortcut that can be put on the Action button.
- Share sheet: a share extension (needs the paid Apple Developer membership and an App Group, so the extension can reach the
  To Learn list, dictionary and translation data); memory ceiling
  ~120 MB with the dictionary and translation model loaded. Safari can supply a page's text to the
  extension, so a shared page needs no download.
- In-app camera: needs camera permission and a usage description. On phones with several back cameras the camera
  switches lenses as the zoom changes, so close text can be photographed with the wide lens.
