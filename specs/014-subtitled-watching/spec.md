# Spec 014: Subtitled Watching (Shows With Reading-Aid Subtitles)

**Status**: Draft idea, not clarified or approved. Lowest priority; may not fit the app.
**Depends on**: screenshot capture (word splitting and the To Learn list).

The user watches shows in the learning language from their own media server, with subtitles that
add the reading aid above each word and a native-language line. Words in the To Learn list are
highlighted and any word can be tapped for its meaning. Watching is a reading aid only.

**Decisions** (owner):
- No words are collected from watching.
- Lowest priority of the learning ideas; streaming services (Netflix, YouTube) stay in
  `docs/vision.md` until this is built.

## User Stories

- **US1 (P1) Connect my media server and pick a show**: FR-001–FR-003.
- **US2 (P1) Watch with reading-aid and translated subtitles**: FR-004–FR-008.
- **US3 (P1) Tap a word to understand it**: FR-009–FR-011.

## Edge Cases

- No learning-language subtitle track → the show plays with a notice.
- Subtitles only as images or burned into the video → the app says they cannot be read.
- Server unreachable → the app says so; nothing else is affected.

## Requirements

| ID | Requirement |
|---|---|
| FR-001 | The user connects one media server by signing in to it; the app lists its libraries, shows, seasons and episodes. |
| FR-002 | Playback resumes where the user stopped, on this or another client of the server. |
| FR-003 | Video streams from the server and is never stored on the phone. |
| FR-004 | The learning-language subtitle track is shown with the reading aid above each word. |
| FR-005 | A native-language line shows under it: the show's own native track when it has one, else an on-device translation. |
| FR-006 | The reading aid and the native line turn on or off independently. |
| FR-007 | Words in the To Learn list are highlighted by familiarity. |
| FR-008 | Controls jump to the previous or next subtitle line, repeat the current one, and shift subtitle timing (kept per video). |
| FR-009 | Each subtitle line is split into words the same way as a captured passage. |
| FR-010 | Tapping a word pauses playback and shows its reading and definitions. |
| FR-011 | Nothing seen or tapped while watching is added to the To Learn list. |

## Success Criteria

| ID | Criterion |
|---|---|
| SC-001 | From opening the app to playing the next episode takes ≤ 3 taps. |
| SC-002 | Subtitles with their reading aid appear within 0.2 s of their time; lines are prepared ahead, off the main actor. |
| SC-003 | The reading aid is right for ≥ 95% of words in a test episode's subtitles. |

## Assumptions

- The user owns the server and its media.
- Only the sign-in and playback requests go to the server and its sign-in service; no word list
  leaves the device. A third-party sign-in is not a category the constitution allows yet.

## Platform Notes (iOS)

- First server: Plex. Its client API is not officially published, so check its terms before
  planning; Jellyfin (open API) is the alternative.
