# Tasks 008: Recognition Quality

Only open tasks; finished ones are in git history. Kit tasks are test-first.

- [ ] **Owner**: add ordinary system screenshots (home screen with Taobao/Translate/Facebook
  icons; 5+ Chinese app screens) and `expected.json` to the gitignored
  `Tests/LiteracyKitTests/Fixtures/reference/` (research R3). Never commit them. Run `swift test`;
  record the Story 1 results in `research.md`.
- [ ] After a few days, pull telemetry from the phone, check R13's bar (rejected 1–2 character passages by confidence and `accepted`), set `minimumRecognitionConfidence` and the Story 1
  numbers from the data, re-run the picture-filter check, and record the final thresholds in `research.md` (spec
  first if a requirement changes, then code). Update issue davidshi96/literacy#2.

- [ ] T063 (#2, owner 2026-11-28) A screen, photo or shared-page sighting keeps its passage's picture-filter numbers
  (`PassageRecord`; additive optional field, new schema version with a migration test on a copy of the current store);
  a word report from To Learn carries them as `numbers`; a sighting without them stays "crop only".

- [ ] T064 (#2, owner 2026-11-28) The backtest judges a To Learn "not text" case that has filter numbers by the
  picture filter's confidence and size rules (pass when they reject it), and the case says the neighbour rule was not
  checked; a case without numbers stays "crop only".
