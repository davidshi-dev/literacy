# Tasks 016: App Gate Practice

**Input**: `spec.md`, `plan.md`, `research.md` (R1-R8), `data-model.md`.
**Order**: test first for every kit task. Work in the `016-app-gate-practice` worktree. Paths from the repo root;
`Kit` = `Packages/LiteracyKit/Sources/LiteracyKit`, `KitTests` = `Packages/LiteracyKit/Tests/LiteracyKitTests`.
Open tasks only: **B** app and extensions (T020-T035), **C** phone checks (T050-T055).

## Range B: app and extensions (simulator, after A)

Shield and monitor extensions (Story 2)
- [ ] T020 `GateShieldContent` (kit-side adapter or `App/Gate/`): title/subtitle/primary/secondary buttons from `Gate.shield`, pure, unit-tested
- [ ] T021 `GateShield/` ShieldConfigurationDataSource: draws `GateShieldContent`, reads only the App Group
- [ ] T022 `GateAction/` ShieldActionDelegate: primary = first meaning, secondary submenu = other three; `Gate.answer`; `.defer`; on a pass lift the shield for the app and start its threshold
- [ ] T023 `GateMonitor/` DeviceActivityMonitor: `eventDidReachThreshold` shields the app again
- [ ] T024 Extensions available from iOS 26.4; setup on an older iOS says gating needs 26.4 (research R7, owner to confirm)

Stand-ins and simulator flow
- [ ] T030 `App/Testing/UITestProfile.swift`: fake authorization (`on|refused`), fixed picker apps, a recording blocker with a test "allowed time ends" button, `-uitest-gate` deck seeding; rows in `docs/testing.md`
- [ ] T031 A test screen rendering `GateShieldContent` with buttons calling `Gate.answer` (DEBUG only)
- [ ] T032 [Story 1] `UITests/GateFlowsUITests`: setup (permission, pick, time, next-open cards), a refused permission's notice and ask again
- [ ] T033 [Story 2] Same class: first meaning in 1 tap, another in 2, a wrong answer shows the right meaning, 5 right answers lift the block, the next open needs 10, the time ending blocks again; set the `executionTimeAllowance`; accessibility audit at default and large type
- [ ] T034 [Story 3] Practice screen shows gates passed and cards answered today and this week (`GateStats`); simulator check in the same class
- [ ] T035 Update the spec's Open paragraphs and story status to what is built; `docs/testing.md` maps `GateFlowsUITests`

## Range C: phone checks (advisory, never ticked as passed unless the owner ran them)

Listed in `quickstart.md`.
- [ ] T050 Shield draws the card on the first frame; primary and "More" buttons; `.defer` redraws
- [ ] T051 A pass lifts the block for the allowed time; the threshold re-blocks even with the app in use, and how late
- [ ] T052 Picker lists the real apps; a token that stops matching (iOS 26.5) reads as a new app
- [ ] T053 Midnight: counts back to 5, an open app stays open
- [ ] T054 Refused/withdrawn permission notice and ask again
- [ ] T055 Deck of 30 lasts; refill timing; first-frame time measured (latency budget)
