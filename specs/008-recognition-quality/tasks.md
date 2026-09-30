# Tasks 008: Recognition Quality

Only open tasks remain; everything else is built and tested (`swift test`).

- [ ] T019 **Owner**: add ordinary system screenshots (home screen with Taobao/Translate/Facebook
  icons; 5+ Chinese app screens) and `expected.json` to the gitignored
  `Tests/LiteracyKitTests/Fixtures/reference/` (research R3). Never commit them. Run `swift test`;
  record the SC-001/SC-002 results in `research.md`.
- [ ] T020 Run device checks D1–D8 in `quickstart.md`; record each result there. Never mark one
  passed without running it.
- [ ] T021 D9: after a few days, pull telemetry, set `minimumRecognitionConfidence` and the FR-003
  numbers from the data, re-run T019, and record the final thresholds in `research.md` (spec
  first if a requirement changes, then code). Update `docs/backlog.md` `cad80bb9`.
- [ ] T038 Run device checks D10–D17 in `quickstart.md`; record each result there.
- [ ] T045 Run device checks D18–D19 in `quickstart.md`. Tune the re-read margin from the checks and
  record it in `research.md`.
