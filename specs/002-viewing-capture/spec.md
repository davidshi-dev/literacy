# Spec 002: Viewing Capture and Sharing

**Status**: Approved · Partly met (0 of 3 stories met; everything is built and the simulator flows pass; the 90% of 20 photos target is unmeasured and the real camera and permission path are phone-only). **Depends on**: screenshot capture (the translated view and the collection rules), language selection, and keyboard typing and capture (the list lives in shared storage, which sharing needs).

Viewing is the capture channel for printed text in the world. The user photographs text with the
app's own camera, or shares an existing photo to the app, and sees it translated in place like a
screenshot. The app also takes anything else worth reading from a share sheet: PDFs, text and
links. Every word is collected under the capture rules.

**Decisions** (owner): content comes in two ways, the app's own camera and the share sheet. The
share sheet accepts images, PDFs, text and links; there is no in-app photo library picker. The main
screen is the To Learn list. Its bottom bar has the photo button at the center, the bar's primary
button; buttons for later features join the bar around it. The photo button is also the shutter: one
tap opens the camera, the next takes the photo. A capture trigger outside the app (a Shortcut, so
the phone's Action button) opens the camera too. Existing photos come in only by sharing from Photos
or any other app; the app never browses the photo library itself. Shared images and PDF pages are
Viewing; shared text and links are Reading.

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed; what is not yet true or checked is
under **Open**.

## User Stories

### Story 1: Photograph text in the app and collect its words (P1) · Partly met

- The app has a camera that takes a photo and opens its translated view automatically, over the photo.
- The To Learn screen has a floating, translucent bottom bar, not an edge-to-edge strip. Its center
  button is the photo button, drawn as the primary control, and it stays centered as other buttons
  are added.
- With the camera closed the photo button shows a camera icon and one tap opens the camera; with it
  open the same button shows a shutter and one tap takes the photo.
- The camera has a close control that leaves without taking a photo and returns to the To Learn
  screen. Closing the translated view of a taken photo returns to the camera, ready for the next one.
- The camera zooms by pinching and shows the zoom level while it is not 1×. It focuses continuously,
  favouring near subjects such as printed text, and refocuses where the user taps, showing where.
- A capture trigger outside the app opens the app on the camera, which counts down 3, 2, 1 on screen,
  takes the photo by itself whatever the app was showing, and shows its translated view.
- Photos are recognized upright however the device was held.
- Photos are collected under the capture rules and follow the chosen language pair. Sightings from
  photos, shared images and PDF pages show as "Viewing".
- Setup explains the camera, how to open it from a capture trigger and sharing.
- Targets:
  - Photo → translated view is at most 1 s slower than a screenshot of comparable text.
  - 100% of a photo's recognized dictionary words are collected with no further taps.
  - From the To Learn screen capturing a sign takes 2 taps of the photo button; from a capture
    trigger, no taps.
  - At least 90% of readable words are collected across 20 indoor photos of printed text.

**Open:**
- Met by simulator flow or unit test: the bottom bar and its two taps, the shutter, closing the camera and the
  translated view, the 3-2-1 countdown from the Open Camera intent, zoom and focus (the photo carries both),
  upright recognition in all eight orientations, a refused camera, a photo with no learning-language text, and
  "Viewing" sightings; photo to view is faster than a screenshot's on average.
- Unmeasured: the 90% of 20 photos (no photo set yet). Zoom sharpness, the real camera and the system camera-permission path (a refusal through
  `AVCaptureDevice`) are phone-only.

### Story 2: Share an image, PDF, text or link into the app (P2) · Partly met

- The app appears in the share sheet of Photos and of any other app that shares images, PDFs, text
  or links, and shows the translated view there.
- Up to 10 images or PDF pages per share are processed, paged; beyond that the first 10 are
  processed and a notice says the rest were skipped.
- Videos are not accepted: the share sheet does not offer the app for a share of only videos. Other
  unsupported items (other file types, a link with no page text) are declined with a message,
  alongside any supported items in the same share. The original is never changed.
- An item still downloading (from iCloud) gets 30 s for an image or PDF and 10 s for text or a link. One
  that doesn't load in time is declined with "Couldn't load one item in time. If it's in iCloud, open it in
  Photos first, then share again.", never with the unsupported-type message.
- Each PDF page is read like a photo.
- Shared text is one or more passages, translated and shown in the same view, with no crop; its
  sightings keep passage text, reading and translation and show as "Reading".
- A shared link is read as the page text the sharing app supplies; the app never loads the link itself.
- 100% of a shared text's recognized dictionary words are collected with no further taps.

**Open:** the intake rules are met by unit tests (12 images page the first 10 and the notice says 2 were skipped;
a page's text is translated while a bare link is declined; an unsupported item is declined beside the image that
is still read; a slow item gets 30 s as a picture or 10 s as text, decided from its type before it loads, and is
declined as too slow, not unsupported). The real share extension runs on the simulator from the app's share host: an image, a 3-page PDF
paged, text by passage ("Reading") and an image with no text each give the right view, and the shared file is
unchanged. Not checked: that the share sheet does not offer the app for videos alone (the activation rule), and
Photos, Files and Notes themselves as the sharing app, including a real iCloud download and whether a Files link carries
its name (phone-only).

### Story 3: Photos and shares stay private (P1) · Partly met

- The full photo or page and its rendering are never persisted (nor saved to the photo library) and
  are discarded on leaving the view. Viewing sightings keep passage text, reading, translation and
  crop. Storage holds no full photo or page after any Viewing capture.
- The app never modifies or deletes photos, files or text in the photo library or the source app.
- A captured or shared image, PDF, text or link never leaves the device.

**Open:** the no-network rule is met (a test scans the app, keyboard, share extension and kit); after the viewing flows
`tools/test.sh` scans the app, group and share extension containers and finds no stored image larger than a crop; the shared file is unchanged; a share before
the app was opened creates no store. Not checked: that a full photo is released on leaving the view.

## Edge Cases

- Cancelling the camera opens and collects nothing; refusing camera permission shows how to allow it.
- Blurry, dim, handwritten or angled photo → only text recognized with confidence is collected.
- Huge photo or dense page → still opens; the summary counts every passage.
- A photo too big for the share sheet's memory is reduced before recognition, never refused.
- A share with no learning-language text → the "language not detected" prompt; nothing is collected.
- Very long shared text or a long PDF → still opens; only the first 10 PDF pages are read.

## Assumptions

- Out of scope: sharing video or other file types, loading links, live camera overlay, an in-app
  photo library picker, filtering by channel.
- The bottom bar's other buttons, and whether the To Learn list is one of them, belong to the
  specs that add them.
- Constitution principle I must list Viewing sightings as persistable, and principle V the channel.

## Platform Notes (iOS)

- Capture trigger: a "Translate Photo" App Intent (a system limitation: a Shortcut cannot use the
  camera without the app on screen), offered as a Shortcut that can be put on the Action button.
- Share sheet: a share extension (needs the paid Apple Developer membership and an App Group, so the
  extension can reach the To Learn list, dictionary and translation data); memory ceiling ~120 MB
  with the dictionary and translation model loaded. Safari can supply a page's text to the extension,
  so a shared page needs no download.
- In-app camera: needs camera permission and a usage description. On phones with several back
  cameras the camera switches lenses as the zoom changes, so close text can be photographed with the
  wide lens.
