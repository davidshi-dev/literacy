# Spec 002: Viewing Capture (Photos)

**Status**: Draft (not scheduled; needs owner approval). **Depends on**: 001 (translated view and
collection rules), 005 (language pair). Replaces the photo-trigger and share-sheet parts of the
old spec 006.

Viewing is the capture channel for printed text in the world. The user photographs text with the
app's own camera, or shares an existing photo to the app, and sees it translated in place like a
screenshot (001). Every word is collected under 001 FR-021–FR-040 with origin "viewing".

**Decisions** (owner, 2026-09-29): photos come in two ways, the app's own camera and sharing a
photo to the app; the earlier Shortcut-based photo trigger is replaced by the in-app camera.

**Open questions** (for `/speckit-clarify`): where the in-app camera is opened from (a button on
the To Learn list, a home-screen shortcut, or both); whether photos can also be picked from the
photo library inside the app.

## User Stories

### US1 - Photograph text in the app and collect its words (P1)

Needs no shared storage, so it is not blocked.

1. **When** the user opens the in-app camera and takes a photo, **Then** its translated view opens
   directly.
2. **Then** its words are collected under 001's rules, with the summary shown.
3. **Given** a sideways or upside-down photo, **Then** text is recognized upright.
4. **Given** the camera is cancelled, **Then** nothing opens or is collected.
5. **Given** camera permission is refused, **Then** the app explains how to allow it.

### US2 - Share a photo into the app (P2)

Blocked on shared storage (Dependencies).

1. **When** a photo is shared to the app, **Then** its translated view appears and words are
   collected.
2. **Given** up to 10 photos, **Then** each is processed and the user can page between them.
3. **Given** more than 10, **Then** the first 10 are processed and the user is told the rest were
   skipped.
4. **Given** a non-image, **Then** the app says only photos are supported and collects nothing.
5. **Then** the original photo is unchanged.

### Edge Cases

- No learning-language text → the "language not detected" prompt (001 FR-005a); nothing collected.
- Blurry, dim, handwritten or angled photo → collect only what is recognized with confidence (the
  screenshot threshold).
- Huge photo or dense page → still opens; the summary counts every passage.
- Mixed languages → only learning-language words collected; all text shown translated.
- Translation data missing → 005 FR-008 offer; words still collected, translations filled later
  (001 FR-026).
- Photo too big for the share sheet's memory → reduced before recognition, never silently refused.

## Requirements

- **FR-001**: Viewing is a capture origin; its sightings show as "Viewing".
- **FR-002**: Photos collect under 001 FR-021–FR-040 and follow 005's language pair.
- **FR-003**: The app has a camera capture that takes a photo and opens its translated view.
- **FR-004**: Setup explains the camera and, once it exists, sharing.
- **FR-005**: Photos are recognized upright however the device was held.
- **FR-006**: The app appears in the share sheet for images and shows the translated view there.
- **FR-007**: Up to 10 images per share; beyond that, the first 10 and a notice.
- **FR-008**: Non-images are declined with a message.
- **FR-009**: Viewing sightings keep passage text, reading, translation and crop; the full photo
  and its rendering are never persisted (nor saved to the photo library) and are discarded on
  leaving the view (001 FR-006).
- **FR-010**: The app never modifies or deletes photos in the photo library or source app.
- **FR-011**: A captured photo never leaves the device (001 FR-007).

### Key Entities

- **Sighting** (001): passage text, reading, translation, crop, origin "viewing".
- **Photo** (transient): only passage crops survive.

## Success Criteria

- **SC-001**: Photo → translated view ≤ 1 s slower than a screenshot of comparable text.
- **SC-002**: 100% of a photo's recognized dictionary words are collected with no further taps.
- **SC-003**: A sign takes ≤ 2 actions to capture: open the camera and press the shutter.
- **SC-004**: ≥ 90% of readable words collected across 20 indoor photos of printed text in the
  learning language.
- **SC-005**: Storage holds no full photo after any Viewing capture.

## Assumptions

- Out of scope: sharing text or video, live camera overlay, filtering by channel.

## Dependencies

- **US2**: storage shared between the app and its share-sheet integration (backlog `share-sheet`);
  the share sheet's memory limit is a planning risk.
- **Constitution**: principle I must list Viewing sightings as persistable, and V lists the
  channel.

## Platform Notes (iOS)

- Share sheet: a share extension (paid Apple Developer membership + App Group); memory ceiling
  ~120 MB with the dictionary and translation model loaded.
- In-app camera: needs camera permission and a usage description.
