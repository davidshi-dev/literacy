# Tasks 016: App Gate Practice

**Input**: `spec.md`, `plan.md`, `research.md` (R1-R8), `data-model.md`.
**Order**: test first for every kit task. Work in the `016-app-gate-practice` worktree. Paths from the repo root;
`Kit` = `Packages/LiteracyKit/Sources/LiteracyKit`, `KitTests` = `Packages/LiteracyKit/Tests/LiteracyKitTests`.
Open tasks only: **C** phone checks (T050-T055).

## Range C: phone checks (advisory, never ticked as passed unless the owner ran them)

Listed in `quickstart.md`.
- [ ] T050 Shield draws the card on the first frame; primary and "More" buttons; `.defer` redraws
- [ ] T051 A pass lifts the block; the usage threshold re-blocks even with the app in use, and how late; time out of the app is not counted; the one-day watch keeps counting across midnight and has no gap at the end of the day; its end a day after the pass takes back what is left; starting the next pass' watch does not fire the old one's end
- [ ] T052 Picker lists the real apps; a token that stops matching (iOS 26.5) reads as a new app
- [ ] T053 Midnight: counts back to 5; an app in use keeps what is left; an app left unused gets closed only at the watch's end (up to a day after the pass, not at midnight)
- [ ] T054 Refused/withdrawn permission notice and ask again
- [ ] T055 Deck of 30 lasts; refill timing; first-frame time measured (latency budget)
