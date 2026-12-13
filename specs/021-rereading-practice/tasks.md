# Tasks: 021 re-reading practice

Units in order; each is one worker run.

- [x] T001 Story 1, kit (U1): `SchemaV11` with `Occasion.rereadAt` and a migration test; `CardKind.reread` kept out of
  preferences, settings rows and session kinds; `RereadSession` picks and orders 5 passages off the main actor and grades
  on "Done" (tapped wrong, untapped due right, others ungraded, `rereadAt` set). `RereadSessionTests`, including 10,000
  sightings with no store job on main.
- [ ] T002 Story 1, app (U2): "Re-read" entry in Practice, `RereadView` (plain text, tap reveals one word's reading and
  meaning, "Done", next passage, end after 5), VoiceOver labels, empty state when no passage qualifies, a failed passage fetch shows an error, not the empty state (`RereadSession.start()` uses `try?` today); flow
  `RereadFlowsUITests` on a seeded list at default and large text.
- [ ] T003 Story 2 (U3): after "Done", a control reveals the passage's translation and crop (crop absent for typed
  sightings); flow step in `RereadFlowsUITests`.
