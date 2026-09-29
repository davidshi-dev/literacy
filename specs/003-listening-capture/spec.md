# Spec 003: Listening Capture (Speech)

**Status**: Draft (not scheduled). US1 MUST NOT be implemented until its gate in Dependencies is
met. **Depends on**: 001 (collection rules), 005 (language pair). Replaces the listening part of
the old spec 006.

Listening is the capture channel for the user's own speech. The user speaks their native language;
a transcription source turns it into text (short snippets, or a recap of the day); the app
translates each phrase into the learning language and collects those words, so the user learns to
say what they actually said. The app receives text only, never audio. Words are collected under
001 FR-021–FR-040 with origin "listening".

**Decisions** (owner, 2026-09-28): speech is in the native language (English) and is translated
into the learning language (Chinese); the reverse is out of scope.

## User Stories

### US1 - Learn the learning-language phrase for what I said today (P3)

The user sends a snippet ("Could you tell me where the train station is?") or the day's recap;
each phrase is translated (请问火车站在哪里？) and its words collected, with the original kept as
the example. Lowest priority only because no source yet hands text to apps.

1. **Given** a snippet in the native language, **Then** each phrase is translated on-device and its
   words collected under 001's rules.
2. **Given** a recap, **Then** each sentence is one phrase.
3. **When** a word's detail is opened, **Then** the sighting shows the translated phrase, its
   reading, the original phrase, origin Listening (snippet/recap), time heard (or received), and a
   machine-translation note.
4. **Given** the same text sent twice, **Then** no duplicate sightings.
5. **Given** translation data for native → learning is missing, **Then** the download is offered
   and the text kept until translated.
6. **Then** a confirmation ("3 phrases · 14 words · 5 new") appears without opening the list.

### Edge Cases

- Text not in the native language → skipped and counted.
- Misheard words → translated as received; the entry can be deleted, splits corrected (001).
- Recap sentences are third-person summaries → collected as written; snippets are more faithful.
- Other people's speech in the text → collected; speakers aren't attributed.
- Transcription unsupported or off → setup explains; other channels unaffected.

## Requirements

- **FR-001**: Listening is a capture origin; its sightings show as "Listening".
- **FR-002**: Accept snippets and recaps from a supported transcription source through the
  hand-off it offers third-party apps. Not built until that hand-off exists.
- **FR-003**: Split text into phrases (a snippet, or each recap sentence) and translate each
  native-language phrase into the learning language on-device.
- **FR-004**: Collect every dictionary word of each translation under 001 FR-021–FR-040, following
  005's language pair.
- **FR-005**: A Listening sighting keeps the translated phrase as its passage, its reading, the
  original phrase in place of the translation, source (snippet/recap), and time heard (or
  received). No image.
- **FR-006**: Listening sightings are marked machine-translated.
- **FR-007**: Text already collected creates no duplicate sightings.
- **FR-008**: Non-native-language phrases are skipped and counted.
- **FR-009**: Without translation data, received text is kept until translated, then discarded.
- **FR-010**: No audio is recorded, received or stored.
- **FR-011**: Show a confirmation with phrase, word and new-word counts.
- **FR-012**: The app's processing stays on-device; how the source makes its text is outside the
  app's control and is disclosed in setup.

### Key Entities

- **Sighting** (001): translated phrase, reading, original phrase, source, time heard,
  machine-translated mark; no crop; origin "listening".
- **Spoken phrase** (transient): one native-language phrase plus time heard; survives only on its
  sighting.

## Success Criteria

- **SC-001**: Snippet → words in To Learn in < 5 s and ≤ 2 taps; a full day's recap < 30 s.
- **SC-002**: Each Listening sighting shows the original, translated phrase and reading on one
  screen.
- **SC-003**: Storage holds no audio after any Listening capture.

## Assumptions

- Out of scope: audio files, speech in the learning language (until a source supports it),
  phrase-level entries, filtering by channel.
- Translations are machine output and may not be how a native speaker would say it.

## Dependencies

- **Gate**: a transcription source ships on the owner's devices **and** documents a way to send
  its text to a third-party app. English support suffices. Re-check before planning.
- **Constitution**: principle I must list Listening sightings as persistable, and V lists the
  channel.

## Platform Notes (iOS)

- Transcription source: Apple Watch **Audio Intelligence** (Series 12 / Ultra 4, watchOS 27; Apple
  Support 148354, read 2026-09-28). **Live Rewind** = snippet (last 15 s, on-device; needs an Apple
  Intelligence iPhone); **Siri Recap** = recap (made with Private Cloud Compute). Apps never get
  audio; saved text can be exported "to other apps, including Notes, Journal, and more". Announced
  2026-09-10 for beta "later this year, starting with English"; no Chinese announced. No Watch app
  is needed, so principle II (iOS only) stands.
