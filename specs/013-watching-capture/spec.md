# Spec 013: Watching Capture (Shows With Reading-Aid Subtitles)

**Status**: Draft idea, not clarified or approved.
**Depends on**: 001-screenshot-translate-and-capture (capture rules and the To Learn list).

The user watches shows in the learning language from their own media server, with subtitles that
add the reading aid (pinyin above each character for Chinese) and a native-language line. Words in
the To Learn list are highlighted, any word can be tapped for its meaning, and words met while
watching are collected. Watching is a capture channel that also teaches.

## User Stories

- **US1 (P1) Connect my media server and pick a show**: FR-001–FR-003.
- **US2 (P1) Watch with reading-aid and translated subtitles**: FR-004–FR-008.
- **US3 (P1) Tap a word to understand it**: FR-009, FR-010.
- **US4 (P2) Collect the words I meet while watching**: FR-011–FR-013.

## Edge Cases

- No learning-language subtitle track → the show plays with a notice; nothing is collected.
- Subtitles only as images or burned into the video → v1 says they cannot be read.
- Server unreachable → the app says so; nothing else is affected.
- Subtitles out of sync → an offset control, kept per video.

## Requirements

- **FR-001**: The user connects one media server by signing in to it; the app lists its libraries,
  shows, seasons and episodes.
- **FR-002**: Playback resumes where the user stopped, on this or another client of the server.
- **FR-003**: Video streams from the server and is never stored on the phone.
- **FR-004**: The learning-language subtitle track is shown with the reading aid above each word.
- **FR-005**: A native-language line is shown under it: the show's own native subtitle track when
  it has one, else an on-device translation.
- **FR-006**: The user can turn the reading aid and the native line on or off independently.
- **FR-007**: Words already in the To Learn list are highlighted by familiarity.
- **FR-008**: Controls jump to the previous or next subtitle line and repeat the current one.
- **FR-009**: Tapping a word pauses playback and shows its reading and definitions.
- **FR-010**: Each subtitle line is split into words the same way as a captured passage.
- **FR-011**: Watching is a capture origin; its sightings show as "Watching".
- **FR-012**: Collection: [NEEDS CLARIFICATION: Options: A every word of every subtitle line shown
  (an episode adds hundreds of sightings); B only lines the user paused on, tapped or replayed;
  C nothing automatic, a "collect this line" button].
- **FR-013**: A sighting keeps the subtitle line, its translation, the show, episode and time in
  the episode; no image.

## Success Criteria

- **SC-001**: From opening the app to playing the next episode takes ≤ 3 taps.
- **SC-002**: The reading aid is right for ≥ 95% of words in a test episode.
- **SC-003**: Subtitles appear within 0.2 s of their time.

## Assumptions

- The user owns the server and its media; the app plays what the server offers.
- Only the server sign-in and playback requests go to the server and its sign-in service; no
  captured content or word list leaves the device. Needs a constitution I amendment, since a
  third-party sign-in is not a listed category.

## Platform Notes (iOS)

- First server: Plex. Its client API is not officially published, so check its terms before
  planning. Jellyfin (open API) is the alternative if Plex's terms don't allow it.
