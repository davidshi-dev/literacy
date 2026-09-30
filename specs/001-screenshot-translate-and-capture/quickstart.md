# Checklist

**Sim** checks run with `tools/simulator_checks.sh`: the simulator is set to Chinese, the app is
reinstalled, and real screenshots of the system's own screens (Settings) are fed in through the
debug capture. **Phone** checks need the Action button, translation packs, airplane mode, real
timing or a week of use, and are still open. Build and unit tests: see CLAUDE.md.

| # | Where | Check | Expected | Covers | Result |
|---|---|---|---|---|---|
| D1 | Sim | Fresh install: setup shows; Done; More → About | Setup steps shown; attribution shown | FR-019, FR-020 | Sim ✓ |
| D1b | Phone | Follow setup through the language-pack download | Step shows completion | FR-019 | Phone ✓ |
| D2 | Sim | Capture a Chinese system screen; tap nothing | Passages shown; "N words · M new"; list gains the words | FR-017, FR-021, FR-027, SC-008 | Sim ✓ |
| D2b | Phone | Bind "Translate Screen" to the Action button; press it on a WeChat/Weibo/web screen | Translated view opens with English over each passage; the toggle shows the original and back | FR-001, FR-003, FR-004 | Phone ✓ |
| D3 | Sim | Toggle in the translated view | Label switches to the original and back | FR-004 | Sim ✓ (label only; the translated text itself is seen in D2b) |
| D4 | Phone | Airplane mode, repeat D2b | Still works and collects | FR-005, SC-006 | Phone ✓ |
| D5 | Phone | Time a ~20-passage screen against a build without collection | View within 0.1 s of before; collection done within 2 s | FR-022, SC-009, SC-010 | Open (SC-001 measured: not met) |
| D5b | Phone | Release build: capture a ~20-passage screen cold, then the same screen again, then a different screen of the same app | The repeat and any screen with ≥ 60% known or single-word passages: every translation < 3 s; any screen: first < 1.5 s, all < 8 s; the repeat translates nothing again; single-word passages show their definition | FR-041–FR-044, SC-001, SC-014 | Phone partial: the repeat took 1.23 s for all 29 (SC-001 met there); first translation 1.10–1.76 s (cold 1.76 s, over 1.5 s); no ≤ 20-passage screen or mostly-known other screen tried (`research.md` R4c) |
| D6 | Sim | Capture the same screen twice | No new words; the word's count unchanged | FR-012, FR-024, FR-040, SC-011 | Sim ✓ |
| D6b | Phone | Open the app on the phone that has repeated example sentences under a word | Each sentence shows once under the word; "Seen N×" equals the sentences listed; no word is missing from the list | FR-040 | Open |
| D7 | Sim | Tap a passage; merge two words; split one | No selection/Save controls; rows "new" or "seen N times"; merge and split work | FR-008, FR-009, FR-028 | Sim ✓ |
| D8 | Sim | Set a word's familiarity from the list row (2 taps); relaunch | Level shown and kept | FR-032, SC-012 | Sim ✓ |
| D9 | Sim | Filter by level; sort Most seen; search an English definition | Only matching entries; most seen first; rows show counts | FR-015, FR-033, FR-036, FR-037 | Sim ✓ |
| D10 | Sim | Open an entry; delete it | Sightings section; confirmation; word gone | FR-038, FR-039 | Sim ✓ (sighting fields not asserted) |
| D11 | Sim | Capture a screen with no Chinese | "not detected" prompt; nothing collected | FR-005a | Sim ✓ |
| D11b | Phone | Remove the language pack; capture | Original shown with a download banner; word sheet works | edge cases | Open |
| D12 | Sim | After the captures above, scan the app's stored files and database | Crops of 600 px or less; no full screenshot | FR-006, SC-005 | Sim ✓ |
| D13 | Phone | After a week of use | ≥ 30 words, storage < 200 MB, no blocking failure | SC-007, SC-013 | Open |

## Reference set (SC-002, SC-004)

Put 20 real screenshots and an `expected.json` (passage texts, word splits) in
`Packages/LiteracyKit/Tests/LiteracyKitTests/Fixtures/reference/` (gitignored, may hold private
content). `swift test --filter ReferenceSetTests` reports recognition coverage (≥ 90%) and split
accuracy (≥ 85%). Not run: the folder does not exist.

## Unit-tested requirements

FR-002, FR-005a, FR-007, FR-009, FR-011, FR-012, FR-014, FR-015, FR-021–FR-026, FR-029–FR-031, FR-033,
FR-035, FR-037, FR-039, FR-040, SC-008, SC-011: `swift test`.
