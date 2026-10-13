# Spec 001: Screenshot Translate & Capture

**Status**: Approved · FR-041–FR-044 partly met; the Sim and Unit checks in `quickstart.md` (D5, D5b, D13) are not automated yet, SC-001 and SC-014 open (D5b), SC-002/SC-004 unmeasured; FR-045–FR-067 and SC-015–SC-021 planned (owner-approved, not built). **Depends on**: 005-language-selection.

The user screenshots an app or screen in the language they are learning. literacy shows it back
with each passage translated in place into their native language, and adds every word on it to a
"To Learn" list, each with the sentence and a crop of where it was met. The screenshot is discarded.

This spec also owns the rules every capture channel follows (FR-021–FR-040).

**Decisions** (owner): v1 is English native, Simplified Chinese learning only; every word from
every channel is collected automatically, none chosen by hand; every sighting keeps passage text
and its crop; familiarity is set by hand and moved by practice answers.

## User Stories

Each story's checks are its requirements below.

- **US1 (P1) Read any screen in your native language with one press**: FR-001–FR-005a, FR-041–FR-044.
- **US5 (P1) Every word from any capture is collected**: FR-011, FR-012, FR-021–FR-027, FR-040.
- **US2 (P2) Word breakdown for a passage**: FR-008, FR-009, FR-028.
- **US6 (P2) Correct a wrong word split**: FR-029, FR-030.
- **US3 (P3) Browse and search the To Learn list**: FR-014, FR-015, FR-038.
- **US7 (P3) Rate familiarity**: FR-031–FR-033, FR-035.
- **US4 (P4) First-run setup**: FR-019, FR-020.
- **US8 (P4) See how often words turn up, remove a word**: FR-036, FR-037, FR-039.
- **US9 (P2) Stay fast, readable and recoverable as the list grows**: FR-045–FR-067.

## Edge Cases

- The learning language is not on screen → FR-005a; nothing is collected.
- Translation data missing → original shown, passages tappable, word sheet works, a banner offers
  the download; collection still happens.
- Long translations shrink, then truncate; the full text is in the word sheet.
- Mixed-language passages: only words of the learning language are words.
- Same screen translated twice → FR-040; nothing is added the second time.
- A word without a dictionary entry is not collected (unless the user made it by merging) and shows
  "no definition".
- View closed mid-collection → what was collected stays; nothing half-written.
- Private content on screen has its passages and crops stored (accepted, constitution I).

## Requirements

Status: **Met** = verified by a passed test, simulator check (Sim); **Built** =
implemented, its Sim or Unit check not automated yet (`quickstart.md`);
**Not met** / **Unmeasured** say why.

**Capture & display**

| ID | Requirement | Status |
|---|---|---|
| FR-001 | Accept a screenshot from the capture trigger and open straight to its translated view. | Met (D2, D2b) |
| FR-002 | Recognize learning-language text as passages with on-screen positions. | Met |
| FR-003 | Translate each passage into the native language and draw it over its position. | Met (D2, D2b) |
| FR-004 | Toggle between translated and original. | Met (D3, D2b) |
| FR-005 | Recognition, translation, segmentation and lookup work offline after setup. | Met (D4) |
| FR-005a | When no learning-language text is recognized, show a "language not detected" prompt, not a translated view. | Met (D11) |

**Translation speed**

| ID | Requirement | Status |
|---|---|---|
| FR-041 | A passage whose text already has a translation stored in this list is shown that translation without being translated again. | Partly met (D5b): works on the phone (owner-observed), could be faster; the Sim timing is not automated |
| FR-042 | A passage that is a single dictionary word is translated with its dictionary definition, not by the translation engine. | Partly met (D5b): works on the phone (owner-observed), could be faster; the Sim timing is not automated |
| FR-043 | Getting the translation engine ready starts when the capture is received, in parallel with recognition, not after it. | Partly met (D5b): works on the phone (owner-observed), could be faster; the Sim timing is not automated |
| FR-044 | Passages that need the engine are translated in reading order, top to bottom. | Partly met (D5b): works on the phone (owner-observed), could be faster; the Sim timing is not automated |

**Speed and scale**

| ID | Requirement | Status |
|---|---|---|
| FR-045 | The recognized passages are shown as soon as recognition and the picture filter finish; nothing else gates that first render (translation, re-reading, the language-pack check, the stored-translation lookup, engine warm-up, crops, collection), and translations then stream in. | Planned |
| FR-046 | Looking up stored translations (FR-041) runs off the UI thread and reads only each sighting's text and translation, never its words. | Planned |
| FR-047 | The translation engine is warmed once per language pair per app session and reused: a capture repeats neither the warm-up nor a language-pack check whose last result was "installed". | Planned |
| FR-048 | A streamed translation updates only its own passage on the overlay, box geometry is computed once per capture, and a burst of updates redraws at most every 100 ms. | Planned |
| FR-049 | Collection looks up existing words and stored passages in one query per capture (not one per passage or word), adds a sighting without loading the word's other sightings, and runs off the UI thread. | Planned |
| FR-050 | Finding a stored passage by its text stays fast as the list grows (SC-016), and the stored-data change that allows it keeps every existing entry and sighting. | Planned |
| FR-051 | Crops are made at most 4 at a time. | Planned (the cap is unmeasured) |
| FR-052 | Retention of stored crops (a cap, pruning) is decided later, with file storage; until then crops are kept and removed only by deletion. | Deferred (owner, 2026-10-01) |
| FR-066 | Dictionary lookups and word splitting do no repeated work: a given text is looked up once per capture. | Planned |
| FR-067 | When a passage's text changes after it is shown (008-recognition-quality FR-026), the overlay shows the new text, words, reading and translation for that passage only, in the same box. | Planned |

**Failure visibility**

| ID | Requirement | Status |
|---|---|---|
| FR-053 | An error after passages are shown keeps them on screen and adds an error banner with a retry; it never replaces the view. | Planned |
| FR-054 | When only some passages were translated, or accepting a tapped picture outline fails, the view says so ("12 of 15 translated", "couldn't add that one") and offers a retry. | Planned |
| FR-055 | Merge and split are shown disabled, with the reason, while collection is still running. | Planned |
| FR-056 | When the To Learn list can't be opened at launch, the app shows a recovery screen with Retry and Report, and never deletes, resets or recreates the list. | Planned |

**Readable and accessible**

| ID | Requirement | Status |
|---|---|---|
| FR-057 | Overlay text is at least 11 pt at the default text size, grows with the phone's text-size setting, marks a truncated passage as truncated, and the full text stays one tap away (FR-008). | Planned |
| FR-058 | A screen reader visits each overlay passage once, in reading order (top to bottom, left to right), reading its translation (its original when toggled) and opening its word sheet; a picture outline is announced as one. | Planned |

**List triage and upkeep**

| ID | Requirement | Status |
|---|---|---|
| FR-059 | A list row swipes to set "Know" (FR-031) and to delete, the delete asking for FR-039's confirmation. | Planned |
| FR-060 | Tapping a capture's summary (FR-027) opens the list showing only that capture's new words, with a "Mark all Know" action. | Planned |
| FR-061 | Typing in search does not refetch the whole list per keystroke: results appear once typing pauses, within SC-020. | Planned |
| FR-062 | A sighting's reading is computed once and kept; no screen derives it again on redraw. | Planned |
| FR-063 | The list title shows the number of entries in the list, and when a filter or search is active also how many match ("12 of 340"). | Planned |
| FR-064 | A row whose familiarity change no longer matches the active filter stays until the filter or sort changes or the list is left; "Mark all Know" (FR-060) offers Undo. | Planned |
| FR-065 | Deleting an entry, and any fix that removes or rewrites a sighting (008-recognition-quality FR-014, FR-015), is safe whatever instant the screen closes, and uses no fixed delay. | Planned |

**Privacy**

| ID | Requirement | Status |
|---|---|---|
| FR-006 | Never persist the full screenshot or its rendering, nor save to the photo library; discard on close or replace. | Met (D12) |
| FR-007 | Never send a captured screenshot off the device; recognized text and translations may be sent, and reports may include a screenshot the user attaches. | Met (`NoNetworkTests`: no source opens a connection or shares an image) |

**Words**

| ID | Requirement | Status |
|---|---|---|
| FR-008 | Tapping a passage shows it, its translation, and its words with reading aids and bundled-dictionary definitions. | Met (D7) |
| FR-009 | Merge adjacent words / split a word into its smallest units, lookups refreshed. | Met (D7) |
| FR-011 | A word stores its readings and definitions and its sightings; a sighting stores passage text, crop (if any), origin, date. No per-word limit. | Met |
| FR-012 | A word is stored at most once per list. | Met |

**To Learn list**

| ID | Requirement | Status |
|---|---|---|
| FR-014 | Opening without a screenshot shows the list, newest first. | Met |
| FR-015 | Search by word, reading aid (tone marks optional where the language has them) and definition. | Met |
| FR-017 | One stored list is shared by every capture channel and the learning phase. | Built (overlay and card share it; keyboard channel not built) |

**Setup & attribution**

| ID | Requirement | Status |
|---|---|---|
| FR-019 | First-run setup covers the capture trigger and translation data, with completion state; reachable later from settings. | Met (D1, D1b) |
| FR-020 | Show the dictionary's attribution as its licence requires. | Met (D1) |

**Collection (every capture channel)**

| ID | Requirement | Status |
|---|---|---|
| FR-021 | When a capture yields passages, add every learnable dictionary word in every passage without user action. | Met (D2) |
| FR-022 | Collection neither waits for translation nor delays the view. | Met; timing open (D5) |
| FR-023 | A new word becomes an entry: readings, definitions, familiarity 1, learning status "new", one sighting. | Met |
| FR-024 | A known word gains one sighting per new passage; familiarity unchanged. | Met |
| FR-025 | A sighting records the passage's reading (one group per word as segmented, other text as is), updated on merge/split; none for a language without a reading aid. | Met |
| FR-026 | A sighting records the passage's translation once available; it is optional. | Met |
| FR-027 | The view shows, unobtrusively and for 8 s after collection finishes, words collected and how many are new; a tap on it in that time opens the new words (FR-060). | Met (D2); the 8 s is planned |
| FR-028 | The word sheet has no selection, Save or Add-all controls; rows show "new" or "seen N times". | Met (D7) |
| FR-029 | Merge/split moves this passage's sightings to the resulting words. | Met |
| FR-030 | An entry with no sightings is removed. | Met |

**Familiarity**

| ID | Requirement | Status |
|---|---|---|
| FR-031 | Each entry has familiarity 1 Unfamiliar · 2 Recognize · 3 Know · 4 Confident · 5 Fully familiar; new entries start at 1. | Met |
| FR-032 | Set it from the list row and from the detail. | Met (D8) |
| FR-033 | Filter the list by familiarity. | Met (D9) |
| FR-035 | Familiarity changes only when the user sets it or a practice answer moves it. | Met for hand changes; practice changes Planned |

**Frequency & removal**

| ID | Requirement | Status |
|---|---|---|
| FR-036 | Rows show sighting count. | Met (D9) |
| FR-037 | Sort by "Newest" (first sighting, default) or "Most seen". | Met |
| FR-038 | Detail lists sightings newest first: passage, reading, translation (if any), crop (if any), origin, date. | Met (D10) |
| FR-039 | Delete an entry and its sightings from the detail, after confirmation. | Met (D10) |
| FR-040 | A passage whose text is already stored in this list is not collected again: no new sighting, no new crop, and it counts toward neither the collected nor the new words. Correcting a passage's text to one already stored in this list removes that sighting instead. | Met (D6) |

### Key Entities

- **To Learn Entry**: one word in one language pair's list: word (unique per list), readings,
  definitions, familiarity, learning status (reserved), first-seen date, sightings.
- **Sighting**: one occasion a word was met, shared by every word in that sentence of a passage (a
  passage of one sentence is one sighting; 008-recognition-quality FR-035): sentence text,
  reading, translation?, crop?, origin (reading, writing, viewing, listening), date.
- **Passage** (transient): recognized text, position, translation; lives while the view is open.

## Success Criteria

| ID | Criterion | Status |
|---|---|---|
| SC-001 | On a screen of ≤ 20 passages where at least 60% are already translated or single words, every passage is translated and shown < 3 s after the screenshot is received. | Built, open (D5b): a repeat of a 29-passage screen took 1.23 s; a mostly-known other screen not tried |
| SC-002 | ≥ 90% of visible passages recognized on a 20-screenshot reference set. | Unmeasured: no reference set yet |
| SC-004 | ≥ 85% of reference-set words split correctly without correction. | Unmeasured: same |
| SC-005 | App storage holds zero full screenshots after use. | Met (D12) |
| SC-006 | The whole flow works in airplane mode after setup. | Met (D4) |
| SC-007 | A week of real use collects ≥ 30 words with no blocking failure. | Open (D13) |
| SC-008 | 100% of a screen's dictionary words are collected with zero taps. | Met (D2) |
| SC-009 | The view appears within 0.1 s of its time without collection, same screen. | Open (D5) |
| SC-010 | Collection for ≤ 20 passages finishes within 2 s of the view appearing. | Open (D5) |
| SC-011 | A word seen N times shows exactly N sightings. | Met |
| SC-012 | Setting familiarity takes ≤ 2 taps from the list. | Met (D8) |
| SC-013 | A week of normal use stores < 200 MB of sightings. | Open (D13) |
| SC-014 | On any screen of ≤ 20 passages, the first translation is shown < 1.5 s and all < 8 s after the screenshot is received. | Built, open (D5b): first 1.10–1.23 s warm, 1.76 s cold (accepted); all < 8 s not tried on a ≤ 20-passage screen |
| SC-015 | On a screen of ≤ 20 passages, the recognized passages are shown < 1.5 s after the screenshot is received and ≤ 100 ms after recognition and the picture filter finish. | Planned (D14): real recognition ended at 0.4–1.1 s (`research.md` R4b); the 100 ms is unmeasured |
| SC-016 | With 10,000 sightings stored, the stored-translation lookup for 70 passages takes ≤ 50 ms and collecting that screen finishes ≤ 1 s after the view appears. | Planned (D15), unmeasured: 64 passages collected in about 0.35 s on a small list |
| SC-017 | No UI-thread stall longer than 100 ms while a 70-passage capture runs, or while a 10,000-word list is searched or scrolled. | Planned (D15), unmeasured |
| SC-018 | On the second and later captures in a session, the engine step ends ≤ 100 ms after the screenshot is received. | Planned (D14): 0.2–1.6 s today (`research.md` R4c) |
| SC-019 | Every new word of a capture is marked Know in ≤ 2 taps from its summary. | Planned (D19) |
| SC-020 | With 10,000 entries, search results appear ≤ 300 ms after typing pauses. | Planned (D15), unmeasured |
| SC-021 | 50 deletes in a row, each leaving the detail at once, cause 0 crashes. | Planned (D20) |

## Assumptions

- Single owner on their own phone.
- Definitions are dictionary definitions, not context meanings.
- Crops are one passage each, shared by the words in it; file-storage retention (FR-052) is decided
  later and until then they are cleaned only by deletion. No sync beyond device backup.

## Platform Notes (iOS)

iPhone, iOS 26+. Capture trigger: a "Translate Screen" Shortcut (Take Screenshot → the app's App
Intent) on the Action button; setup gives instructions and a link, since a multi-step Shortcut
cannot be installed programmatically. Translation data: the Translation framework's language-pack
download.
