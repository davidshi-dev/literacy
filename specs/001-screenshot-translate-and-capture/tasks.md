# Tasks

Only open tasks; finished ones are in git history. Kit tasks are test-first.

- [ ] ⚑ Collect 20 reference screenshots with the owner and run `ReferenceSetTests` (Stories 1, 3); tune paragraph grouping if under target

## Story 4: Learned list, and no 10,000-word list checks (owner, 2026-11-17; #116)

- [x] L1 Remove the 10,000-entry search (300 ms) and list scroll/search stall checks: `UITests/CaptureScaleFlowsUITests.swift`
  test04's list part, the search part of `tools/test.sh`'s stall check, the seed size only they need; keep the 70-passage
  capture stall check, on the ordinary test list. Update `docs/testing.md` and `research.md`'s targets table to match.
- [x] L2 Kit test, then code: the To Learn list's query and counts leave out familiarity 5; a Learned query returns only
  familiarity 5, searched like To Learn; a capture's sighting of a familiarity-5 word leaves it at 5.
- [x] L3 App: a Learned list opened from the To Learn screen (browse, search, open a word); lowering familiarity there
  returns the word to To Learn; a word set to 5 stays until the list is next sorted, filtered or reopened; the
  familiarity filter offers 1 to 4. A flow covers each, with the accessibility audit.


## Story 12: Delete or hide a sentence (011 Story 10, #173)

- [x] H3 Kit test, then code: a fill-the-gap card's sentence carries the hint's controls: `canHide`/`hideSentence`, `deleteSentence`
  and `reportSource` use the card's shown sighting (`Card.shownSightingID`), and the card is rebuilt with the same identity. App:
  `PracticeSessionView.fillGap` shows `deleteSentenceControl`.
