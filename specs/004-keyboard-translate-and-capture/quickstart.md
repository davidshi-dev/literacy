# Device checklist: Keyboard (Type & Capture)

Core logic is covered by `swift test` (`KeyboardSessionTests`, `CEDICTMeaningTests`, `StoreMigrationTests`,
`KeyboardSessionTests`, `CEDICTMeaningTests`). The keyboard itself needs the phone. Order matters: run D0, D1 and D2
before anything else, and D3 before D4.

| # | Where | Check | Expected | Covers | Result |
|---|---|---|---|---|---|
| D0 | Phone | Install over the current build, open the app, open To Learn | Every earlier word and its examples are there, counts unchanged | FR-020, SC-008 | Phone ✓ |
| D1 | Phone | Add the keyboard, allow Full Access, type "where is the station" in Notes | A Chinese translation with pinyin appears within 1.4 s and is inserted on tap | FR-006, SC-010 | Phone ✓ (owner-reported: Apple translation works inside the keyboard; timing not recorded) |
| D2 | Phone | Use it for a minute; note whether the system ever kills it | Appears in < 1 s; suggestions update < 0.2 s per key; no crash or blank keyboard | SC-004, SC-005 | Open |
| D3 | Phone | Type "train station"; wait; tap 火车站; open the app | A spinner shows while typing and 火车站 with pinyin appears about 0.4 s after you stop; it is in To Learn, the sighting shows the word, pinyin, "train station", keyboard marker; done in < 10 s | FR-006, FR-015, FR-016, FR-021, SC-001, SC-010 | Open |
| D4 | Phone | Insert a sentence translation | Its words are collected once each; one example lists them | FR-015, FR-016 | Open |
| D5 | Phone | Type "friend", "eating", then nonsense such as "qzxvkj" | 朋友 first, then other words for friend; "eating" finds 吃; the nonsense gets a translation or "Translation isn't available" and return inserts it as typed | FR-006, FR-007, FR-009, SC-002 | Open |
| D6 | Phone | Turn Full Access off; type and insert | Suggestions and insertion work, one notice, nothing collected; note which language pair it used | FR-018 | Not needed (owner: Full Access is always on) |
| D7 | Phone | Airplane mode | Translation works if the pack is installed; the keyboard opens either way | FR-023, SC-006 | Open |
| D8 | Phone | Translate a single word (friend), long-press the suggestion | All its definitions, nothing inserted | FR-008 | Open |
| D9 | Phone | A password field and a banking app | System keyboard used | Edge cases | Open |
| D10 | Phone | Change the native language in the app, come back to the keyboard | Follows the change | FR-005 | Open |
| D11 | Phone | Setup screen before and after enabling the keyboard | Step explains Full Access, shows complete once enabled, stays reachable | FR-026 | Open |
| D12 | Phone | Insert the same word twice; delete a word in the app | Two sightings, one entry; deleting removes both | FR-015, FR-022 | Open |
| D14 | Phone | Type a 10-word sentence quickly, then a long one; turn haptics off in Setup → keyboard and type | Keys respond at once with a tap each and the click if system clicks are on; a spinner (not text) shows while translating; no lag or dropped keys; no taps when off | FR-006, FR-027, SC-004 | Open |
| D15 | Phone | Compare with the system keyboard side by side in light and dark appearance, in Notes | Key shapes, spacing, colours, the preview bubble on letters, the shift and delete keys, and the bar look the same; tapping the typed text in the bar inserts it as typed | FR-028 | Open |
| D16 | Phone | In Notes tap `123`, then `#+=`, type a few symbols, tap `123`, then `ABC` | `#+=` sits at the left of the bottom letter row on the numbers page; the symbols page shows `[ ] { } # % ^ * + =` / `_ \ | ~ < > € £ ¥ •` with `123` in its place; each symbol joins the text in the bar, `123` returns to the numbers page, `ABC` to the letters | FR-003 | Open |
| D17 | Phone | Type "friend", wait for suggestions, tap the arrow at the right of the bar (anywhere in its 52 pt width, edge and corners included, first time every time), scroll the list, tap a suggestion; open it again and long-press one; tap the up arrow; clear the text while it is open | The list replaces the keys at the same keyboard height; the bar never scrolls sideways; a tap inserts and closes; long-press shows definitions; the up arrow restores the keys; clearing the text closes the list | FR-029 | Open |
| D18 | Phone | In Notes type "where is it", tap `?`, then `123` and `!`; tap return; repeat but tap a suggestion instead of return | Nothing reaches the note until return or a suggestion: the bar reads "where is it?!" and the note stays empty; with nothing typed, a symbol goes straight to the note | FR-009 | Open |
| D19 | Phone | Tap letters, space, delete, shift and `123` slowly and as fast as you can, in light and dark mode | Each key turns a lighter grey while the finger is down, even on the quickest tap; a letter shows a bubble above it, inside the keyboard on the top row too; the bubble goes when the finger lifts | FR-028 | Open |
| D20 | Phone | In Notes, type the same ten sentences of about ten words on the system keyboard and then on this one, five at normal speed and five as fast as you can; also type with both thumbs, tap between keys and at the screen edges (q, p, delete), slide a finger from one key to its neighbour before lifting, double-tap shift, and hold delete | Time and wrong or missing letters are each within 10% of the system keyboard's; no tap in a gap or at an edge is lost; overlapping thumbs enter every key in order; sliding changes the letter; double-tap shift turns caps lock on; held delete speeds up like the system keyboard's; note which keys the system keyboard enters on landing and on lifting in `research.md` | FR-030–FR-035, SC-011 | Open |
| D21 | Phone | With Instruments (signposts) on the keyboard process: touch down to redraw, focus a field with the keyboard closed then type at once, then pause and note the first translation | Pressed state within one frame; keys respond < 0.3 s after the keyboard appears; first translation within 1 s of the pause after the translator is warmed; no key waits for a suggestion, dictionary lookup or save; peak memory recorded | FR-033, FR-036–FR-038, SC-012, SC-014 | Open |
| D13 | Phone | A week of daily use | ≥ 20 new words, no blocking failure | SC-009 | Open |
| D22 | Phone | Spike first: load the engine in the keyboard, type "nihaoma", watch memory in Instruments | 你好吗 offered; engine opens the prebuilt tables; peak memory recorded and under the limit | FR-039, SC-006 | Open |
| D23 | Sim | Type `woxiangchifan`, `xian`, `xi'an`, `xyz`, `hello` | Sentence candidate first; `xian` and `xi'an` split differently; invalid letters stay as typed | FR-039–FR-041 | Open |
| D24 | Phone | Type `nihaoma`, choose 你好, then space | 你好 is inserted at once; `ma` stays with new candidates; space inserts the first | FR-042, FR-043 | Open |
| D25 | Phone | Type `ni`, return; space and delete with nothing typed; `，。？！` | Letters inserted as typed; ordinary space and delete; Chinese punctuation | FR-043–FR-045 | Open |
| D26 | Phone | Hold space ~0.4 s with and without letters typed; insert a suggestion; try return and cancel | Haptic and mode label; no space inserted; typed letters become the query; each exit returns to typing, empty | FR-047–FR-049, SC-018 | Open |
| D27 | Phone | Choose a rare phrase for its letters, retype them; clear learned choices in the app; retype | It ranks first next time, then not after clearing; no learning without Full Access | FR-051, FR-052, SC-019 | Open |
| D28 | Phone | Type words by pinyin; open To Learn; then insert a search suggestion | Typed words absent; the search word present | FR-053 | Open |
| D29 | Phone | Time 10-syllable sentences against the system Chinese keyboard; airplane mode; a week of use | Within 25%; works offline; never killed | SC-015, SC-017, SC-006 | Open |
| U1 | Mac | `swift test`: 100 sentences and 200 words through `RimeDecoder` | Top 3 ≥ 80% and top 5 ≥ 95% | SC-016 | Open |
| U2 | Mac | `swift test`: `KeyboardBoundaryTests` and per-mode builds | No mode imports the other; each builds alone | FR-050, SC-020 | Open |

