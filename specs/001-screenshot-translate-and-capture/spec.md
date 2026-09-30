# Spec 001: Screenshot Translate & Capture

**Status**: Approved · FR-041–FR-044 partly met; the Phone checks in `quickstart.md` (D5, D5b, D11b, D13) are open, SC-001 and SC-014 open (D5b), SC-002/SC-004 unmeasured. **Depends on**: 005-language-selection.

The user screenshots an app or screen in the language they are learning. literacy shows it back
with each passage translated in place into their native language, and adds every word on it to a
"To Learn" list, each with the sentence and a crop of where it was met. The screenshot is discarded.

This spec also owns the rules every capture channel follows (FR-021–FR-040).

**Decisions** (owner): v1 is English native, Simplified Chinese learning only; every word from
every channel is collected automatically, none chosen by hand; every sighting keeps passage text
and crop; familiarity is set by hand until the learning phase.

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

Status: **Met** = verified by a passed test, simulator check (Sim) or device check; **Built** =
implemented, its Phone check still open (`quickstart.md`);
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
| FR-041 | A passage whose text already has a translation stored in this list is shown that translation without being translated again. | Partly met (D5b): works on the phone, could be faster |
| FR-042 | A passage that is a single dictionary word is translated with its dictionary definition, not by the translation engine. | Partly met (D5b): works on the phone, could be faster |
| FR-043 | Getting the translation engine ready starts when the capture is received, in parallel with recognition, not after it. | Partly met (D5b): works on the phone, could be faster |
| FR-044 | Passages that need the engine are translated in reading order, top to bottom. | Partly met (D5b): works on the phone, could be faster |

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
| FR-027 | The view shows, unobtrusively, words collected and how many are new. | Met (D2) |
| FR-028 | The word sheet has no selection, Save or Add-all controls; rows show "new" or "seen N times". | Met (D7) |
| FR-029 | Merge/split moves this passage's sightings to the resulting words. | Met |
| FR-030 | An entry with no sightings is removed. | Met |

**Familiarity**

| ID | Requirement | Status |
|---|---|---|
| FR-031 | Each entry has familiarity 1 Unfamiliar · 2 Recognize · 3 Know · 4 Confident · 5 Fully familiar; new entries start at 1. | Met |
| FR-032 | Set it from the list row and from the detail. | Met (D8) |
| FR-033 | Filter the list by familiarity. | Met (D9) |
| FR-035 | Familiarity changes only when the user changes it. | Met |

**Frequency & removal**

| ID | Requirement | Status |
|---|---|---|
| FR-036 | Rows show sighting count. | Met (D9) |
| FR-037 | Sort by "Newest" (first sighting, default) or "Most seen". | Met |
| FR-038 | Detail lists sightings newest first: passage, reading, translation (if any), crop (if any), origin, date. | Met (D10) |
| FR-039 | Delete an entry and its sightings from the detail, after confirmation. | Met (D10) |
| FR-040 | A passage whose text is already stored in this list is not collected again: no new sighting, no new crop, and it counts toward neither the collected nor the new words. A list never holds two sightings with the same passage text: when it does, they are merged into the earliest, keeping every word linked and each word's sighting count equal to its sightings. | Built (D6, D6b) |

### Key Entities

- **To Learn Entry**: one word in one language pair's list: word (unique per list), readings,
  definitions, familiarity, learning status (reserved), first-seen date, sightings.
- **Sighting**: one occasion a word was met, shared by every word in that passage: passage text,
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

## Assumptions

- Single owner on their own phone.
- Definitions are dictionary definitions, not context meanings.
- Crops are one passage each, shared by the words in it; no storage cap or cleanup beyond deletion.
  No sync beyond device backup.
- How familiarity and counts drive practice is the learning phase's spec.

## Platform Notes (iOS)

iPhone, iOS 26+. Capture trigger: a "Translate Screen" Shortcut (Take Screenshot → the app's App
Intent) on the Action button; setup gives instructions and a link, since a multi-step Shortcut
cannot be installed programmatically. Translation data: the Translation framework's language-pack
download.
