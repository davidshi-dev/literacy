# Feature Specification: Screenshot Translate & Save to "To Learn"

**Feature Branch**: `001-screenshot-translate`

**Created**: 2026-09-28

**Status**: Draft

**Input**: User description: "On iOS, capture whatever is on screen with one press (Action button or
Back Tap), show that screenshot back with its Simplified Chinese text translated to English in
place, and let me save individual words from it to my 'to learn' dictionary. Keep the source
sentence and a cropped image of where the word came from; discard the screenshot itself."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Read any screen in English with one press (Priority: P1)

While using any app that shows Simplified Chinese (a chat, a web page, a menu photo), the user
presses the Action button (or double-taps the back of the phone). Within a moment, literacy opens
showing that exact screen, with each piece of Chinese text covered by its English translation in
the same position. The user can switch back and forth between the original and the translation to
match English to characters.

**Why this priority**: This is the core loop and delivers value alone: understanding Chinese on
any screen, from any app, without copying text.

**Independent Test**: With the shortcut installed, open a screen containing Chinese in any app,
press the trigger, and confirm the translated view appears with English aligned over the
original text and the toggle working.

**Acceptance Scenarios**:

1. **Given** the shortcut is set up and a screen shows Chinese text, **When** the user presses the
   trigger, **Then** literacy opens showing that screen with every recognized Chinese passage
   overlaid by its English translation at the same position.
2. **Given** the translated view is showing, **When** the user activates the original/translated
   toggle (button or press-and-hold), **Then** the original screen is shown without overlays, and
   releasing or toggling again restores the English.
3. **Given** the translated view is showing, **When** the user closes it, **Then** the screenshot
   and its translated rendering are discarded and cannot be recovered from the app.
4. **Given** the device is offline and first-run setup was completed, **When** the user presses the
   trigger, **Then** the translated view still works.

---

### User Story 2 - Save individual words to the "To Learn" dictionary (Priority: P2)

> Superseded by 003-auto-collect: every word is added automatically; the word sheet keeps
> merge/split as a correction tool.

From the translated view, the user taps a passage. A sheet shows the full Chinese passage, its
English translation, and the passage broken into individual words, each with pinyin and an
English definition. The user picks the words they want to learn and saves them in one action.
Each saved word keeps the passage it came from and a small cropped image of that area of the
screen, so they later remember where they saw it.

**Why this priority**: Turns reading into a growing personal vocabulary, the input for the
Phase 2 learning experience.

**Independent Test**: Tap a passage in a translated view, select two words, save, and confirm
both appear in the To Learn list with pinyin, definition, source passage and cropped image.

**Acceptance Scenarios**:

1. **Given** the translated view, **When** the user taps a passage, **Then** a sheet shows the
   passage, its translation, and one row per word with characters, pinyin and first definition;
   punctuation, numbers and Latin text are not listed as words.
2. **Given** the word sheet, **When** the user selects words and confirms save, **Then** each
   selected word is added to the To Learn dictionary with its pinyin, definitions, the source
   passage, and a cropped image of the passage's area.
3. **Given** a word already in the To Learn dictionary, **When** it appears in a word sheet,
   **Then** it is marked "✓ Saved" and cannot be selected or saved again.
6. **Given** the word sheet, **When** the user taps "Add all", **Then** every word in the passage
   not already saved is added in one action, and all rows show "✓ Saved".
7. **Given** the translated view, **When** the user chooses "Add all on screen", **Then** every
   word in every passage not already saved is added, each with its own passage as source, and
   the user sees how many words were added.
4. **Given** the word breakdown split a word incorrectly, **When** the user merges two adjacent
   words or splits a word into single characters, **Then** the rows update with the looked-up
   pinyin and definitions for the corrected word(s).
5. **Given** a word with no dictionary definition, **When** it appears in the sheet, **Then** it is
   shown as "no definition" and can still be saved.

---

### User Story 3 - Review and reprioritize the "To Learn" list (Priority: P3)

The user opens literacy directly and sees their To Learn list, newest first. They can search it
by characters, pinyin or English, open an entry to see every source passage and crop it was saved
from, and push words they care less about to a lower priority tier so the learning phase shows
them less often. Words are never deleted; a pushed-back word can be brought forward again.

**Why this priority**: Keeps the list focused; without reprioritizing, low-value words compete
with the ones the user cares about. It is useful
only once Story 2 exists.

**Independent Test**: With several saved words, search for one by pinyin, open it to see its
sources, push another back a tier, and confirm the list reflects both after relaunch.

**Acceptance Scenarios**:

1. **Given** saved words, **When** the user opens literacy without a screenshot, **Then** the To
   Learn list is shown, newest first, with count of entries.
2. **Given** the list, **When** the user types in search, **Then** entries matching characters,
   pinyin (with or without tone marks) or English definitions are shown.
3. **Given** an entry, **When** the user opens it, **Then** all its sources are shown, each with
   passage, cropped image and capture date.
4. **Given** an entry, **When** the user pushes it back (swipe or from detail), **Then** it moves
   one tier lower (Now → Later → Rarely), shows its tier, and keeps all its sources.
5. **Given** an entry already in the lowest tier (Rarely), **When** the user pushes it back,
   **Then** it stays in Rarely.
6. **Given** a pushed-back entry, **When** the user brings it forward, **Then** it returns to Now.
7. **Given** the list, **When** the user filters by tier, **Then** only entries in that tier are
   shown.

---

### User Story 4 - First-run setup (Priority: P4)

On first launch, literacy walks the user through the one-time steps: installing the
"Translate Screen" shortcut, assigning it to the Action button or Back Tap, and downloading the
on-device Chinese→English translation language data.

**Why this priority**: Required before Story 1 works for anyone but the developer; for personal
use the steps can initially be done by hand, so it follows the core stories.

**Independent Test**: On a fresh install, follow the setup screens and confirm the trigger works
from another app afterward.

**Acceptance Scenarios**:

1. **Given** a fresh install, **When** the user opens literacy, **Then** setup explains and links to
   each step, and shows which steps are complete.
2. **Given** translation language data is not yet downloaded, **When** setup reaches that step,
   **Then** the system download prompt is presented.
3. **Given** setup is complete, **When** the user opens literacy later, **Then** the To Learn list
   is shown and setup is reachable from settings.

---

### Edge Cases

- **No Chinese on screen**: the view says "No Chinese text found" and offers to close.
- **Translation language data missing**: the original screen is shown with passages still
  tappable; the word sheet (pinyin and definitions) still works; a banner offers the download.
- **App opened without a screenshot**: the To Learn list is shown.
- **Dense screens / long translations**: every passage stays tappable; English that does not fit
  shrinks, then truncates, with full text in the word sheet.
- **Mixed Chinese/English passages**: only Chinese words are listed as saveable words.
- **Traditional characters on screen**: out of scope; recognition targets Simplified Chinese;
  whatever is recognized is handled the same way.
- **Trigger pressed while literacy is already showing a translated view**: the new screenshot
  replaces the current one.
- **Removing words or sources**: not offered; words are reprioritized, never deleted (v1).
- **A saved word seen again**: shown as saved and not re-addable; its tier is unchanged.

## Requirements *(mandatory)*

### Functional Requirements

**Capture & display**

- **FR-001**: The system MUST accept a screenshot sent by a system shortcut and open directly to
  the translated view for it.
- **FR-002**: The system MUST recognize Simplified Chinese text in the screenshot, grouped into
  passages with their on-screen positions.
- **FR-003**: The system MUST translate each passage into English and render the translation over
  the passage's position on the screenshot.
- **FR-004**: Users MUST be able to toggle between the translated and original screenshot.
- **FR-005**: Recognition, translation, segmentation and dictionary lookup MUST work without a
  network connection once first-run setup is complete.

**Privacy & retention**

- **FR-006**: The full screenshot and its translated rendering MUST NOT be written to persistent
  storage or the photo library, and MUST be discarded when the view is closed or replaced.
- **FR-007**: No captured content (images, text, translations) may be sent off the device.

**Word breakdown & saving**

- **FR-008**: Tapping a passage MUST show the passage, its translation, and a list of its Chinese
  words, each with pinyin and English definition(s) from a bundled dictionary.
- **FR-009**: Users MUST be able to merge adjacent words and split a word into single characters,
  with lookups refreshed for the result.
- **FR-010**: Users MUST be able to select any number of words and save them in one action. *(Superseded by 003-auto-collect: words are collected automatically, no selection or Add all.)*
- **FR-011**: Each saved word MUST store: characters, pinyin, definitions, and a source record of
  the passage text, a cropped image of the passage's area, how it was captured (screenshot), and
  when.
- **FR-012**: A word MUST be stored at most once. Words already saved MUST NOT be selectable or
  re-saved from the word sheet or by the Add-all actions (amended 2026-09-28: re-saving no longer
  adds another source).
- **FR-013**: Words already saved MUST be visibly marked in the word sheet.
- **FR-013a**: The word sheet MUST offer "Add all", saving every unsaved word in the passage. *(Superseded by 003-auto-collect: words are collected automatically, no selection or Add all.)*
- **FR-013b**: The translated view MUST offer "Add all on screen", saving every unsaved word in
  every passage, each with its own passage text and crop as its source, and report the count. *(Superseded by 003-auto-collect: words are collected automatically, no selection or Add all.)*

**To Learn list**

- **FR-014**: The system MUST show the To Learn list, newest first, when opened without a
  screenshot.
- **FR-015**: Users MUST be able to search the list by characters, pinyin (tone marks optional)
  and English.
- **FR-016**: Users MUST be able to view an entry's sources, push an entry back one priority tier
  (Now → Later → Rarely), and bring it forward to Now. The system MUST NOT offer deletion of
  entries in this feature. *(Superseded by 003-auto-collect: tiers replaced by 1–5 familiarity; entries can be deleted.)*
- **FR-016a**: Users MUST be able to filter the list by tier; each entry MUST show its tier. *(Superseded by 003-auto-collect: tiers replaced by 1–5 familiarity; entries can be deleted.)*
- **FR-017**: The To Learn dictionary MUST be stored so that future capture channels (e.g., a
  keyboard) and the learning phase can read and add to the same list.
- **FR-018**: Each entry MUST carry a priority tier (default Now) and a learning status field, set
  to "new" by this feature. The learning phase uses the tier to show lower-tier words less often;
  the learning status is reserved
  for the learning phase. *(Superseded by 003-auto-collect: tiers replaced by 1–5 familiarity; entries can be deleted.)*

**Setup & attribution**

- **FR-019**: The system MUST provide first-run setup covering the shortcut, trigger assignment and
  translation language data, showing completion state for each step.
- **FR-020**: The system MUST display attribution for the bundled dictionary as its licence
  requires.

### Key Entities

- **To Learn Entry**: one word the user wants to learn. Characters (unique), pinyin, definitions,
  date first saved, priority tier (Now / Later / Rarely), learning status (reserved for Phase 2),
  and one or more Sources. Never deleted in this feature.
- **Source**: one occasion a word was saved. Passage text, cropped image of the passage area,
  capture origin (screenshot now; keyboard later), capture date. Belongs to one entry.
- **Passage** (transient): recognized Chinese text with position on the screenshot and its
  translation. Exists only while the translated view is open.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: From pressing the trigger, the translated view is fully shown in under 3 seconds for
  a typical screen (≤ 20 passages) on the owner's iPhone.
  **Status (2026-09-28): unmet.** Measured on a 12-line screen: first English at 1.1–1.5 s, all
  lines at 4.4–4.7 s, limited by on-device translation (~290 ms/line, serial). See research.md.
- **SC-002**: On a reference set of 20 real Chinese screenshots (chats, web, social, menus), at
  least 90% of visible Chinese passages are recognized and overlaid.
- **SC-003**: Saving a word takes at most 3 taps after the translated view appears (tap passage,
  select word, save). *(Superseded by 003-auto-collect: words are collected automatically, no selection or Add all.)*
- **SC-004**: At least 85% of words in the reference set are split correctly without manual
  merge/split.
- **SC-005**: After using the feature, inspection of the app's storage finds zero full
  screenshots; only saved crops exist.
- **SC-006**: The whole flow works in airplane mode after setup.
- **SC-007**: The owner uses it on real screens for one week and saves at least 30 words without
  hitting a blocking failure.

## Assumptions

- Single user (the owner) on an iPhone with an Action button or Back Tap, running iOS 26 or
  later; App Store release comes later and is not blocked by any choice here.
- Source language is Simplified Chinese, target English; other languages are out of scope.
- The keyboard, Apple Watch listening, web app and learning phase are separate future specs.
- Definitions are dictionary definitions, not context-specific meanings; a context meaning may be
  added later.
- Saved crops are small (single passage area), so storage growth is modest; no storage limits or
  cleanup policy in v1.
- No sync or backup beyond what the device provides in v1.
- The first-run setup may be minimal (instructions plus links) for personal use.
