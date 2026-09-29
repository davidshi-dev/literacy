# Spec 003: Listening Capture (Speech)

**Status**: Draft. Do not implement until the gate in Dependencies is met. **Depends on**:
001-screenshot-translate-and-capture (collection rules), 005-language-selection.

Listening is the capture channel for the user's own speech. The user speaks their native language;
a transcription source turns it into text (short snippets, or a recap of the day); the app
translates each phrase into the learning language and collects those words, so the user learns to
say what they actually said. The app receives text only, never audio. Words are collected with
origin "listening".

**Decisions** (owner): speech is in the native language (English) and is translated into the
learning language (Chinese); the reverse is out of scope.

## User Stories

- **US1 (P3) Learn the learning-language phrase for what I said today**: FR-001–FR-012. The user
  sends a snippet ("Could you tell me where the train station is?") or the day's recap; each
  phrase is translated (请问火车站在哪里？) and its words collected, with the original kept as the
  example. Lowest priority only because no source yet hands text to apps.

## Edge Cases

- Text not in the native language → skipped and counted.
- Misheard words are translated as received; the entry can be deleted and splits corrected.
- Recap sentences are third-person summaries → collected as written.
- Other people's speech in the text is collected; speakers aren't attributed.
- Transcription unsupported or off → setup explains; other channels unaffected.

## Requirements

- **FR-001**: Listening is a capture origin; its sightings show as "Listening".
- **FR-002**: Accept snippets and recaps from a supported transcription source through the hand-off
  it offers third-party apps.
- **FR-003**: Split text into phrases (a snippet, or each recap sentence) and translate each
  native-language phrase into the learning language on-device.
- **FR-004**: Collect every dictionary word of each translation under the capture rules, following
  the chosen language pair.
- **FR-005**: A sighting keeps the translated phrase as its passage, its reading, the original
  phrase in place of the translation, source (snippet/recap) and time heard (or received). No
  image.
- **FR-006**: Listening sightings are marked machine-translated.
- **FR-007**: Text already collected creates no duplicate sightings.
- **FR-008**: Non-native-language phrases are skipped and counted.
- **FR-009**: Without translation data, received text is kept until translated (the download is
  offered), then discarded.
- **FR-010**: No audio is recorded, received or stored.
- **FR-011**: Show a confirmation with phrase, word and new-word counts ("3 phrases · 14 words · 5
  new") without opening the list.
- **FR-012**: The app's processing stays on-device; how the source makes its text is outside the
  app's control and is disclosed in setup.

## Success Criteria

- **SC-001**: Snippet → words in To Learn in < 5 s and ≤ 2 taps; a full day's recap < 30 s.
- **SC-002**: Each sighting shows the original, translated phrase and reading on one screen.
- **SC-003**: Storage holds no audio after any Listening capture.

## Assumptions

- Out of scope: audio files, speech in the learning language, phrase-level entries, filtering by
  channel. Translations are machine output and may not match a native speaker's phrasing.

## Dependencies

- **Gate**: a transcription source ships on the owner's devices and documents a way to send its
  text to a third-party app. English support suffices. Re-check before planning.
- Constitution principle I must list Listening sightings as persistable, and principle V the
  channel.

## Platform Notes (iOS)

- Transcription source: Apple Watch Audio Intelligence (Series 12 / Ultra 4, watchOS 27). Live
  Rewind is the snippet (last 15 s, on-device; needs an Apple Intelligence iPhone); Siri Recap is
  the recap (Private Cloud Compute). Apps never get audio; saved text can be exported to other
  apps. Announced for beta starting with English; no Chinese announced. No Watch app is needed, so
  principle II (iOS only) stands.
