# Spec 002: Viewing Capture and Sharing

**Status**: Approved · Met (3 of 3 stories met). **Depends on**: screenshot capture (the translated view and the collection rules), language selection, and keyboard typing and capture (the list lives in shared storage, which sharing needs).

Viewing is the capture channel for printed text in the world. The user photographs text with the
app's own camera, or shares an existing photo to the app, and sees it translated in place like a
screenshot. The app also takes anything else worth reading from a share sheet: PDFs, text and
links. Every word is collected under the capture rules.

**Decisions** (owner): content comes in two ways, the app's own camera and the share sheet. The
share sheet accepts images, PDFs, text and links; there is no in-app photo library picker. The app's
screens are tabs in an edge-to-edge translucent bottom bar: To Learn, Practice, the photo button
raised in the center as the bar's primary button, Alarms, App gate. The app's colours come from its
icon (deep green, mint, cream, coral), with a light and a dark mode variant: the app's accent (selected
tab, links, default buttons) and the photo button use them instead of the system blue (owner, 2026-11-15). The photo button is also the shutter: one
tap opens the camera, the next takes the photo. A capture trigger outside the app (a Shortcut, so
the phone's Action button) opens the camera too. Existing photos come in only by sharing from Photos
or any other app; the app never browses the photo library itself. Shared images and PDF pages are
Viewing; shared text and links are Reading.

## User Stories

### Story 1: Photograph text in the app and collect its words (P1) · Met

- The app has a camera that takes a photo and opens its translated view automatically, over the photo.
- The app has an edge-to-edge, translucent bottom bar, not a floating one, on every tab: To Learn
  (the tab the app opens on), Practice, the photo button, Alarms, App gate. Each tab is an icon with a
  short label under it, the selected one highlighted; one tap switches to it. The photo button sits in
  the center, larger, filled in the icon's colours, and rising above the bar as the primary control. The bar is roomy, not a thin strip, and
  its top edge rises around the photo button in one smooth, continuous curve, so bar and button read as
  one shape.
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
- Setup has no camera or sharing explainer: the camera button and Share sheet are used directly.
- Targets:
  - Photo → translated view is at most 1 s slower than a screenshot of comparable text.
  - 100% of a photo's recognized dictionary words are collected with no further taps.
  - From the To Learn screen capturing a sign takes 2 taps of the photo button; from a capture
    trigger, no taps.
  - At least 90% of readable words are collected across 20 indoor photos of printed text.

**Open:** the 90% of 20 photos target is unmeasured (no photo set yet). Zoom sharpness, the real camera and the
system camera-permission path are phone-only.

### Story 2: Share an image, PDF, text or link into the app (P2) · Met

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

**Open:** phone-only: Photos, Files and Notes as the sharing app, a real iCloud download, and whether a Files link
carries its name.

### Story 3: Photos and shares stay private (P1) · Met

- The full photo or page and its rendering are never persisted (nor saved to the photo library) and
  are discarded on leaving the view. Viewing sightings keep passage text, reading, translation and
  crop. Storage holds no full photo or page after any Viewing capture.
- The app never modifies or deletes photos, files or text in the photo library or the source app.
- A captured or shared image, PDF, text or link never leaves the device.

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
- What each tab shows belongs to its own spec (001 To Learn, 011 Practice, 012 Alarms, 016 App gate).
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
