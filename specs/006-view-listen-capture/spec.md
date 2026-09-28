# Feature Specification: Viewing & Listening Capture Channels

**Feature Branch**: `006-view-listen-capture`

**Created**: 2026-09-28

**Status**: Draft (not scheduled; written now for later development). Story 3 MUST NOT be
implemented until Apple ships Live Rewind / Siri Recap with a hand-off to third-party apps.

**Input**: User description: "Add a new spec for this app, which is to collect extra sources. The
current sources are writing (from keyboard) and reading (from screenshots). I want to add 2 more:
from viewing (i.e. share photo to app, also add a shortcut to be able to take photo and then
translate text in photo and send to vocab list) as well as from listening, which will be using the
new Apple Watch feature of always listening. You can't implement these specs yet but I want to
write the spec now for development later."

Today two channels feed the To Learn list: **Reading** (screenshot translate, 001 + 003) and
**Writing** (literacy keyboard, 004). This spec adds **Viewing** (text in photos of the physical
world or photos already on the phone) and **Listening** (speech heard around the owner, caught by
Apple Watch). Both collect exactly as 003 does: every word, automatically, one sighting per passage.

Research on the Apple Watch feature (2026-09-28, Apple Support article 148354 "About Audio
Intelligence features on Apple Watch Series 12 and Apple Watch Ultra 4"):

- "Always listening" is **Audio Intelligence** on Apple Watch Series 12 / Ultra 4 with watchOS 27.
  Its speech features are **Live Rewind** (double-press the Digital Crown to see a text snippet of
  the last 15 seconds of speech, processed on-device; the snippet can be saved to the Siri app) and
  **Siri Recap** (ambient, AI-generated conversation *summaries* made with Private Cloud Compute).
- Raw audio is never accessible to apps. Saved snippets and summaries can be exported "to other
  apps, including Notes, Journal, and more".
- Live Rewind and Siri Recap ship in beta "later this year, starting with English"; Chinese
  support is not announced. Live Rewind also needs an Apple Intelligence iPhone (iPhone 16 or
  later).

Decision confirmed with the owner on 2026-09-28: Listening works the other way round from the
other channels. The owner speaks **English** during the day; Live Rewind snippets and Siri Recap
summaries capture those English phrases as text; literacy translates each phrase into **Chinese**
and collects the Chinese words, so the owner learns how to say in Chinese what they actually said
in English. English-first matches Apple's launch language. literacy only ever receives text,
never audio. Story 3 is not implemented until Apple ships these features with a way to hand the
text to literacy (see Dependencies).

The two channels are independent. Following constitution principle V, each channel gets its own
plan → tasks → implement cycle; Viewing can be built long before Listening.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Photograph text and collect its words in one step (Priority: P1)

The owner is in a restaurant with a Chinese menu. They press the Action button (or a Control
Center / Lock Screen control) set to the "Translate Photo" shortcut. The camera opens; they take
a photo of the menu. The translated view of the photo appears, as it does for a screenshot, and
every Chinese word on the menu is added to To Learn, with no further taps.

**Why this priority**: This extends the owner's most-used flow (trigger → translated view →
collected) to the physical world. It reuses the existing shortcut hand-off, so, unlike the share
sheet, it is not blocked on the App Group.

**Independent Test**: With an empty list, run the Translate Photo shortcut, photograph a printed
page containing 火车站 in two separate lines and 出口 once; confirm the translated view appears,
火车站 has 2 sightings and 出口 has 1, each sighting labelled Viewing with its passage crop.

**Acceptance Scenarios**:

1. **Given** the Translate Photo shortcut is set up, **When** the owner runs it and takes a photo,
   **Then** the translated view of that photo opens with no further step.
2. **Given** the translated view of a photo opens, **When** its passages are recognized, **Then**
   every learning-language word with a dictionary entry is collected under 003's rules
   (new entry or new sighting, familiarity unchanged, collection summary shown).
3. **Given** the photo was taken sideways or upside down, **When** it is translated, **Then** the
   text is recognized in its correct orientation.
4. **Given** the owner cancels the camera, **When** the shortcut ends, **Then** nothing is opened
   and nothing is collected.
5. **Given** first-run setup or the setup guide, **When** the owner opens it, **Then** it explains
   how to add the Translate Photo shortcut and assign it to a trigger, alongside the existing
   Translate Screen instructions.

---

### User Story 2 - Share a photo into literacy (Priority: P2)

The owner took a photo of a street sign yesterday, or received a photo of a notice in WeChat.
They open it, tap Share, choose literacy, and see the translated view of the photo; its words are
collected.

**Why this priority**: Covers photos already on the phone and images in other apps. Lower than
Story 1 because it needs the share extension, which is blocked on the paid Developer Program
membership (backlog `share-sheet`).

**Independent Test**: Share a photo of printed Chinese from Photos to literacy; confirm the
translated view appears in the share sheet and the words are in To Learn with Viewing sightings.
Share the same photo from a messaging app; confirm the same result.

**Acceptance Scenarios**:

1. **Given** a photo in Photos or any app that shares images, **When** the owner shares it to
   literacy, **Then** the translated view of the photo appears and its words are collected.
2. **Given** the owner shares several photos at once (up to 10), **When** literacy receives them,
   **Then** each is translated and collected, and the owner can page between them.
3. **Given** more than 10 photos are shared, **When** literacy receives them, **Then** the first
   10 are processed and the owner is told the rest were skipped.
4. **Given** something that is not an image is shared, **When** literacy receives it, **Then** it
   says only photos are supported and collects nothing.
5. **Given** the share completes, **When** the owner returns to the source app, **Then** the
   original photo is unchanged.

---

### User Story 3 - Learn the Chinese for what I said today (Priority: P3)

During the day the owner speaks English: ordering coffee, asking for directions, chatting with a
colleague. Afterwards they send a Live Rewind snippet ("Could you tell me where the train station
is?") or their day's Siri Recap to literacy. literacy translates each English phrase into Chinese
(请问火车站在哪里？), keeps the Chinese phrase with its pinyin and the original English as the
example, and collects every Chinese word in it. Over time the To Learn list fills with the Chinese
for the owner's own everyday speech.

**Why this priority**: Turns the owner's own daily speech into study material, the most personally
relevant source there is. Lowest priority only because it depends on Apple features that are not
yet shipped and whose hand-off to third-party apps is not yet documented.

**Independent Test**: On a supported Watch, say "Could you tell me where the train station is?",
save the Live Rewind snippet and send it to literacy; confirm 火车站 gains one sighting labelled
Listening whose example is the Chinese translation with pinyin and the English original, with no
image.

**Acceptance Scenarios**:

1. **Given** a Live Rewind snippet in the native language (English), **When** the owner sends it
   to literacy, **Then** each phrase is translated into the learning language (Chinese) on-device
   and every dictionary word of the translation is collected under 003's rules.
2. **Given** a Siri Recap summary, **When** the owner sends it to literacy, **Then** each sentence
   of the summary is treated as one phrase: translated and collected the same way.
3. **Given** a collected phrase, **When** the owner opens a word's detail, **Then** the sighting
   shows the Chinese phrase, its pinyin, the original English, the origin Listening (Live Rewind
   or Recap), the time heard (or received, if not provided), and a note that the Chinese is a
   machine translation of what was said.
4. **Given** the same snippet or recap is sent twice, **When** literacy receives it the second
   time, **Then** no duplicate sightings are created.
5. **Given** the translation pack for native → learning language is missing, **When** a snippet
   arrives, **Then** literacy offers the download and keeps the text until translation succeeds;
   nothing is lost.
6. **Given** the phrases were collected, **When** the owner checks, **Then** confirmation
   ("3 phrases · 14 words · 5 new") appears without having to open the To Learn list.

---

### Edge Cases

- Photo contains no text in the learning language → a clear "no Chinese text found" message; no
  entries created.
- Photo is blurry, low-light, handwritten or at a steep angle → recognize what is legible; do not
  collect characters recognized with low confidence (same threshold as screenshots).
- Very large photo (full camera resolution) or dense text (a full menu page) → translated view
  still opens; collection summary counts all passages.
- Photo mixes the learning language with the native language → only learning-language words are
  collected; all text is still shown translated.
- Translation pack for the current language pair is missing → same offer to download as 005
  FR-008; words are still collected, translations filled once available (003 FR-005b).
- Share extension memory ceiling → a photo too large to process in the share sheet is reduced
  before recognition, never rejected silently.
- Listening text is not in the native language (e.g. someone nearby spoke another language) →
  phrases not in the native language are skipped, and the owner is told how many.
- Listening text has recognition errors (misheard words) → translated as received; the owner can
  delete the entry (003 FR-018). Word-split correction (003 Story 2) applies to the Chinese phrase.
- Recap sentences are third-person summaries ("You asked about train times") rather than the
  owner's words → translated and collected as written; the Live Rewind snippet is the more
  faithful source.
- Very long recap (a full day) → every sentence is processed; confirmation counts phrases.
- Recap or snippet contains other people's words (Apple does not attribute speakers) → collected
  as well; literacy cannot tell who spoke.
- Owner's Watch or iPhone does not support these features, or they are off → setup explains the
  requirement; Viewing, Reading and Writing are unaffected.

## Requirements *(mandatory)*

### Functional Requirements

**All channels**

- **FR-001**: The system MUST record two new capture origins, **Viewing** (photo) and **Listening**
  (speech snippet), alongside the existing screenshot and keyboard origins.
- **FR-002**: Sighting details and origin labels MUST use the channel names Reading (screenshot),
  Writing (keyboard), Viewing (photo) and Listening (speech).
- **FR-003**: Both new channels MUST collect under 003's rules: every dictionary word of the
  current learning language, one sighting per word per passage, familiarity unchanged, pinyin and
  native-language translation recorded, collection summary shown.
- **FR-004**: Both new channels MUST respect 005's learning and native language settings.

**Viewing — shortcut (Story 1)**

- **FR-005**: The system MUST offer a "Translate Photo" shortcut action that accepts a photo and
  opens the translated view of it.
- **FR-006**: The setup guide MUST explain how to build or add a shortcut that takes a photo with
  the camera and passes it to Translate Photo, and how to assign it to the Action button, Control
  Center or Lock Screen.
- **FR-007**: A photo taken by the shortcut MUST NOT be saved to the owner's photo library by
  literacy.

**Viewing — share sheet (Story 2)**

- **FR-008**: The system MUST appear in the share sheet for images from any app and show the
  translated view of the shared photo inside the share sheet.
- **FR-009**: The share sheet MUST accept up to 10 images per share, translating and collecting
  each; beyond 10, the first 10 are processed and the owner is told the rest were skipped.
- **FR-010**: Non-image items MUST be declined with a message; nothing is collected.

**Viewing — shared rules**

- **FR-011**: Photos MUST be recognized in their correct orientation regardless of how the device
  was held.
- **FR-012**: A Viewing sighting MUST keep its passage text, pinyin, translation and a cropped image
  of the passage region, like a screenshot sighting. The full photo and its translated rendering
  MUST NOT be persisted by literacy and MUST be discarded when the owner leaves the view.
- **FR-013**: literacy MUST NOT modify or delete photos in the owner's library or in the source app.

**Listening (Story 3)**

- **FR-014**: The system MUST accept text from Apple Watch Live Rewind snippets and Siri Recap
  summaries through the hand-off Apple provides to third-party apps (share / export of a saved
  snippet or summary). Until that hand-off exists, Story 3 is not implemented.
- **FR-015**: The system MUST split received text into phrases (a snippet or each sentence of a
  recap) and translate each native-language phrase into the learning language on-device.
- **FR-016**: The system MUST collect every dictionary word of each translated phrase under 003's
  rules (FR-003).
- **FR-017**: A Listening sighting MUST keep the translated (Chinese) phrase as its passage, its
  pinyin, the original native-language phrase in place of the translation, the source (Live
  Rewind or Recap), and the time heard (or time received when not provided). It has no image.
- **FR-018**: Listening sightings MUST be marked as machine-translated from the owner's speech,
  so the owner knows the Chinese was not heard from a native speaker.
- **FR-019**: Text identical to text already collected MUST NOT create duplicate sightings.
- **FR-019a**: Phrases not in the native language MUST be skipped and counted in the confirmation.
- **FR-019b**: If translation is unavailable (pack missing), received text MUST be kept until it
  can be translated; it is discarded once collected.
- **FR-019c**: literacy MUST NOT record, receive or store audio. Only phrase text is persisted.
- **FR-019d**: After collection, the owner MUST see a confirmation with phrase, word and new-word
  counts.

**Privacy**

- **FR-020**: All processing by literacy MUST stay on-device (constitution principle I). literacy
  sends nothing to a network service; how Apple produces a snippet or recap is outside
  literacy's control (Siri Recap uses Apple's Private Cloud Compute) and is disclosed in setup.

### Key Entities

- **Sighting** (from 003): gains origins Viewing and Listening. A Viewing sighting has passage
  text, pinyin, translation, crop, origin, date. A Listening sighting has the Chinese
  translation of the spoken phrase (as passage), pinyin, the original English phrase, source
  (Live Rewind / Recap), time heard, and a machine-translated mark; no crop.
- **Capture Origin**: screenshot (Reading), keyboard (Writing), photo (Viewing), speech (Listening).
- **Spoken Phrase** (transient until collected): one native-language phrase from a Live Rewind
  snippet or a Siri Recap sentence, plus the time heard when provided. It survives only as the
  English original on its sighting.
- **Photo** (transient): the image received from the shortcut or share sheet. Only passage crops
  survive.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: From taking the photo to the translated view appearing takes no more than 1 second
  longer than the screenshot channel on comparable text.
- **SC-002**: After a photo is shot or shared, 100% of its recognized dictionary words are in To
  Learn with zero further taps.
- **SC-003**: Capturing a physical sign takes at most 2 actions: the trigger and the shutter.
- **SC-004**: On a test set of 20 photos of printed Chinese (menus, signs, packaging) taken in
  normal indoor light, at least 90% of the words a reader can see are collected.
- **SC-005**: From sending a Live Rewind snippet to its Chinese words being in To Learn takes
  under 5 seconds and at most 2 taps; a full day's recap completes within 30 seconds.
- **SC-005a**: For every Listening sighting, the owner can see the English they said next to its
  Chinese translation and pinyin in one screen.
- **SC-006**: After any Viewing or Listening capture, literacy's storage contains no full photo
  and no audio; only words, sighting text and passage crops.

## Assumptions

- Same owner, iPhone and language settings as 005 (learning language Simplified Chinese).
- The Translate Photo shortcut reuses the hand-off already used by Translate Screen, so Story 1
  needs no App Group and can be built before Story 2.
- The owner has, or will buy, an Apple Watch Series 12 or Ultra 4 and an Apple Intelligence
  iPhone before Story 3 is scheduled.
- Sharing text (as opposed to images) into literacy, video, a live camera overlay, and audio files
  are out of scope; they can be separate backlog items.
- Filtering the To Learn list by channel is out of scope; origins are shown per sighting only.
- Listening collects words, like every channel; the whole Chinese phrase is kept as the sighting's
  example rather than as its own To Learn entry. Phrase-level learning belongs to the learning
  phase.
- Speech already in the learning language (Chinese heard nearby) is out of scope for Story 3;
  Live Rewind is not announced for Chinese. It can be added once Apple supports it.
- The Chinese is on-device machine translation; it may not be how a native speaker would say it.

## Dependencies

- **Story 2**: paid Apple Developer Program membership and App Group (backlog `share-sheet`). The
  share extension memory ceiling (~120 MB with the dictionary and translation model loaded) is a
  planning risk.
- **Story 3 (gate: do not implement until met)**: Apple ships Live Rewind and/or Siri Recap
  (announced 2026-09-10 for beta "later this year", English first) on the owner's devices, **and**
  documents a way to send a saved snippet or summary to a third-party app. English support is
  already announced, which is all this direction needs. Re-check Apple's documentation before
  planning Story 3.
- **Constitution**: principle I must be amended to list Viewing sightings (passage text + crop)
  and Listening sightings (translated phrase + its English original) among what may be persisted. Principle V names
  "watch listening" as its own channel; this spec holds two channels at the owner's request, with
  separate plan cycles. Story 3 needs no literacy Watch app, so principle II (iOS only) stands.
