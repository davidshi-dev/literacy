# Feature Specification: Viewing & Listening Capture Channels

**Feature Branch**: `006-view-listen-capture` · **Created**: 2026-09-28

**Status**: Draft (not scheduled). US3 MUST NOT be implemented until its gate in Dependencies is
met.

**Input**: "Add a new spec for this app, which is to collect extra sources. The current sources are
writing (from keyboard) and reading (from screenshots). I want to add 2 more: from viewing (i.e.
share photo to app, also add a shortcut to be able to take photo and then translate text in photo
and send to vocab list) as well as from listening, which will be using the new Apple Watch feature
of always listening. You can't implement these specs yet but I want to write the spec now for
development later."

Channels today: **Reading** (screenshots, 001/003) and **Writing** (keyboard, 004). This adds
**Viewing** (photos) and **Listening** (text transcribed from speech around the owner). Both
collect exactly as 003 does.

Owner decision (2026-09-28): Listening runs the other way. The owner speaks **English**; a
transcription source turns it into text (short snippets, or a recap of the day); literacy
translates each phrase into **Chinese** and collects those words, so the owner learns to say what
they actually said. literacy receives text only, never audio.

Each channel gets its own plan cycle (constitution V); Viewing can ship long before Listening.

## User Scenarios & Testing

### US1 - Photograph text and collect its words (P1)

At a restaurant, the owner presses the photo capture trigger, photographs the menu, and gets the
translated view; every word is collected. It reuses the screenshot hand-off, so it is not blocked
on shared storage.

**Independent Test**: Photograph a page with 火车站 on two lines and 出口 once; 火车站 has 2
Viewing sightings, 出口 1, each with a crop.

1. **When** the trigger is used and a photo taken, **Then** its translated view opens directly.
2. **Then** its words are collected under 003's rules, with the summary shown.
3. **Given** a sideways or upside-down photo, **Then** text is recognized upright.
4. **Given** the camera is cancelled, **Then** nothing opens or is collected.
5. **Then** setup explains the photo trigger next to the screenshot trigger.

### US2 - Share a photo into literacy (P2)

The owner shares a photo (a sign from yesterday, a notice from a chat) to literacy and sees its
translated view; words are collected. Blocked on shared storage (Dependencies).

**Independent Test**: Share a photo of printed Chinese from the gallery, then from a chat app;
both show the translated view and add Viewing sightings.

1. **When** a photo is shared to literacy, **Then** its translated view appears and words are
   collected.
2. **Given** up to 10 photos, **Then** each is processed and the owner can page between them.
3. **Given** more than 10, **Then** the first 10 are processed and the owner is told the rest were
   skipped.
4. **Given** a non-image, **Then** literacy says only photos are supported and collects nothing.
5. **Then** the original photo is unchanged.

### US3 - Learn the Chinese for what I said today (P3)

The owner sends a snippet ("Could you tell me where the train station is?") or the day's recap to
literacy; each phrase is translated to Chinese (请问火车站在哪里？) and its words collected, with the
English kept as the example. Lowest priority only because no source yet hands text to apps.

**Independent Test**: Say the sentence, save the snippet, send it; 火车站 gains one Listening
sighting with the Chinese, pinyin and English, no image.

1. **Given** a snippet in the native language, **Then** each phrase is translated on-device and
   its words collected under 003's rules.
2. **Given** a recap, **Then** each sentence is one phrase.
3. **When** a word's detail is opened, **Then** the sighting shows Chinese, pinyin, English
   original, origin Listening (snippet/recap), time heard (or received), and a machine-translation
   note.
4. **Given** the same text sent twice, **Then** no duplicate sightings.
5. **Given** the native → learning pack is missing, **Then** the download is offered and the text
   kept until translated.
6. **Then** a confirmation ("3 phrases · 14 words · 5 new") appears without opening the list.

### Edge Cases

- No learning-language text → "no Chinese text found"; nothing collected.
- Blurry, dim, handwritten or angled photo → collect only what is recognized with confidence
  (screenshot threshold).
- Huge photo or dense page → still opens; summary counts every passage.
- Mixed languages → only learning-language words collected; all text shown translated.
- Pack missing → 005 FR-008 offer; words still collected, translations filled later (003 FR-005b).
- Photo too big for the share sheet's memory → reduced before recognition, never silently refused.
- Listening text not in the native language → skipped and counted.
- Misheard words → translated as received; the entry can be deleted, splits corrected.
- Recap sentences are third-person summaries → collected as written; snippets are more faithful.
- Other people's speech in the text → collected; speakers aren't attributed.
- Transcription unsupported or off → setup explains; other channels unaffected.

## Requirements

**All channels**

- **FR-001**: New capture origins **Viewing** (photo) and **Listening** (speech).
- **FR-002**: Origin labels: Reading (screenshot), Writing (keyboard), Viewing, Listening.
- **FR-003**: Both collect under 003's rules (every learnable dictionary word, one sighting per word
  per passage, familiarity kept, reading and translation recorded, summary shown).
- **FR-004**: Both follow 005's language pair.

**Viewing — trigger (US1)**

- **FR-005**: A photo capture trigger takes a photo and opens its translated view.
- **FR-006**: Setup explains how to set it up.
- **FR-007**: literacy never saves the photo to the library.

**Viewing — share sheet (US2)**

- **FR-008**: literacy appears in the share sheet for images and shows the translated view there.
- **FR-009**: Up to 10 images per share; beyond that, the first 10 and a notice.
- **FR-010**: Non-images are declined with a message.

**Viewing — shared**

- **FR-011**: Photos are recognized upright however the device was held.
- **FR-012**: Viewing sightings keep passage text, reading, translation and crop; the full photo
  and rendering are never persisted and are discarded on leaving the view.
- **FR-013**: literacy never modifies or deletes photos in the library or source app.

**Listening (US3)**

- **FR-014**: Accept snippets and recaps from a supported transcription source through the
  hand-off it offers third-party apps. Not built until that hand-off exists.
- **FR-015**: Split text into phrases (a snippet, or each recap sentence) and translate each
  native-language phrase into the learning language on-device.
- **FR-016**: Collect every dictionary word of each translation (FR-003).
- **FR-017**: A Listening sighting keeps the translated phrase as its passage, its reading, the
  original phrase in place of the translation, source (snippet/recap), and time heard (or
  received). No image.
- **FR-018**: Listening sightings are marked machine-translated.
- **FR-019**: Text already collected creates no duplicate sightings.
- **FR-019a**: Non-native-language phrases are skipped and counted.
- **FR-019b**: Without translation, received text is kept until translated, then discarded.
- **FR-019c**: No audio is recorded, received or stored.
- **FR-019d**: Show a confirmation with phrase, word and new-word counts.

**Privacy**

- **FR-020**: literacy's processing stays on-device; how the source makes its text is outside
  literacy's control and is disclosed in setup.

### Key Entities

- **Sighting** (003): Viewing = passage text, reading, translation, crop. Listening = translated
  phrase, reading, original phrase, source, time heard, machine-translated mark; no crop.
- **Spoken Phrase** (transient): one native-language phrase plus time heard; survives only on its
  sighting.
- **Photo** (transient): only passage crops survive.

## Success Criteria

- **SC-001**: Photo → translated view ≤ 1 s slower than a screenshot of comparable text.
- **SC-002**: 100% of a photo's recognized dictionary words collected with no further taps.
- **SC-003**: A sign takes ≤ 2 actions to capture: trigger and shutter.
- **SC-004**: ≥ 90% of readable words collected across 20 indoor photos of printed Chinese.
- **SC-005**: Snippet → words in To Learn in < 5 s and ≤ 2 taps; a full day's recap < 30 s.
- **SC-005a**: Each Listening sighting shows English, Chinese and pinyin on one screen.
- **SC-006**: Storage holds no full photo and no audio after any Viewing or Listening capture.

## Assumptions

- Out of scope: sharing text, video, live camera overlay, audio files, filtering by channel,
  Chinese speech (until a source supports it), phrase-level entries.
- Translations are machine output and may not be how a native speaker would say it.

## Dependencies

- **US2**: storage shared between the app and its share-sheet integration (backlog
  `share-sheet`); the share sheet's memory limit is a planning risk.
- **US3 gate**: a transcription source ships on the owner's devices **and** documents a way to
  send its text to a third-party app. English support suffices. Re-check before planning.
- **Constitution**: principle I must list Viewing and Listening sightings as persistable;
  principle V's "watch listening" channel is covered here with separate plan cycles.

## Platform Notes (iOS)

- Photo trigger: a "Translate Photo" Shortcut (take photo → App Intent) on the Action button,
  Control Center or Lock Screen; same hand-off as Translate Screen, so no App Group needed.
- Share sheet: a share extension (paid membership + App Group); memory ceiling ~120 MB with
  dictionary and translation model loaded.
- Transcription source: Apple Watch **Audio Intelligence** (Series 12 / Ultra 4, watchOS 27; Apple
  Support 148354, read 2026-09-28). **Live Rewind** = snippet (last 15 s, on-device; needs an Apple
  Intelligence iPhone); **Siri Recap** = recap (made with Private Cloud Compute). Apps never get
  audio; saved text can be exported "to other apps, including Notes, Journal, and more". Announced
  2026-09-10 for beta "later this year, starting with English"; no Chinese announced. No literacy
  Watch app is needed, so principle II (iOS only) stands.
