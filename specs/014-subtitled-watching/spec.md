# Spec 014: Subtitled Watching (Shows With Reading-Aid Subtitles)

**Status**: Draft idea, not clarified · Not met (0 of 3 stories met). Lowest priority; may not fit
the app.
**Depends on**: screenshot capture (word splitting and the To Learn list).

The user watches shows in the learning language from their own media server, with subtitles that
add the reading aid above each word and a native-language line. Words in the To Learn list are
highlighted and any word can be tapped for its meaning. Watching is a reading aid only.

**Decisions** (owner):
- No words are collected from watching.
- Lowest priority of the learning ideas; streaming services (Netflix, YouTube) stay in
  `docs/vision.md` until this is built.

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed; what is not yet true or checked is
under **Open**.

## User Stories

### Story 1: Connect my media server and pick a show (P1) · Not met

- The user connects one media server by signing in to it; the app lists its libraries, shows,
  seasons and episodes.
- Playback resumes where the user stopped, on this or another client of the server.
- Video streams from the server and is never stored on the phone.
- Targets:
  - From opening the app to playing the next episode takes ≤ 3 taps.

### Story 2: Watch with reading-aid and translated subtitles (P1) · Not met

- The learning-language subtitle track is shown with the reading aid above each word.
- A native-language line shows under it: the show's own native track when it has one, else an
  on-device translation.
- The reading aid and the native line turn on or off independently.
- Words in the To Learn list are highlighted by familiarity.
- Controls jump to the previous or next subtitle line, repeat the current one, and shift subtitle
  timing (kept per video).
- Targets:
  - Subtitles with their reading aid appear within 0.2 s of their time; lines are prepared ahead,
    off the main actor.
  - The reading aid is right for ≥ 95% of words in a test episode's subtitles.

### Story 3: Tap a word to understand it (P1) · Not met

- Each subtitle line is split into words the same way as a captured passage.
- Tapping a word pauses playback and shows its reading and definitions.
- Nothing seen or tapped while watching is added to the To Learn list.

## Edge Cases

- No learning-language subtitle track → the show plays with a notice.
- Subtitles only as images or burned into the video → the app says they cannot be read.
- Server unreachable → the app says so; nothing else is affected.

## Assumptions

- The user owns the server and its media.
- Only the sign-in and playback requests go to the server and its sign-in service; no word list
  leaves the device. A third-party sign-in is not a category the constitution allows yet.

## Platform Notes (iOS)

- First server: Plex. Its client API is not officially published, so check its terms before
  planning; Jellyfin (open API) is the alternative.
