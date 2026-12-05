# Plan 016: App Gate Practice

## Approach

- **Kit** (`LiteracyKit/Gate/`, no UI, tested from the command line): `Gate` is what the shield extensions and
  the app share through the App Group defaults: the prepared deck of cards, `shield(for:)` (the card, the count
  left, the right meaning of a wrong answer), `answer(choice:for:)` (grade, count, drop the card) and
  `recordPractice(in:)` (queued answers become practice answers). `GateLedger` keeps each gated app's day (5,
  +5 per pass, midnight reset, allowed time kept across midnight) keyed by an opaque string; `GateSettings`
  the allowed time (5/15/30, default 15); `GateStats` gates passed and cards answered by day (Story 3).
  `GatePreparer` builds the deck with word practice's `PracticeSession` (new `prepare()`; choose-meaning, 4
  meanings), To Learn first, then the month's set (`SessionConfiguration.fillWords`), then common words.
- **Shield** (research R1): `LiteracyGateShield` (ShieldConfigurationDataSource) draws `Gate.shield`;
  `LiteracyGateAction` (ShieldActionDelegate) calls `Gate.answer` and returns `.defer`; on a pass it lifts the
  shield for that app and starts its usage-threshold monitor. `LiteracyGateMonitor` (DeviceActivityMonitor)
  shields the app again at the threshold (R3). None opens a store (R2).
- **App**: `GateSetupView` (permission, `FamilyActivityPicker`, allowed time, each app's cards for the next
  open, the off notice); on becoming active it records the pending answers and refills the deck. The Practice
  screen shows Story 3's counts. Wiring only; the rules are in the kit.
- **Simulator** (research R8): shields, the extensions, the picker's apps and thresholds do not run there. Stand-ins
  behind protocols replace authorization, the picker (fixed app keys), the shield store and the threshold (a
  test button ends the allowed time); `GateShieldContent` (title, subtitle, primary and secondary buttons made
  from `Gate.shield`) is one function shared by the shield extension and a test screen that renders it, whose
  buttons call `Gate.answer`. `-uitest-gate` seeds a deck. The system pieces are phone checks (`quickstart.md`).

## Constitution Check

- I On-device: gated apps, counts and answers stay in the App Group; nothing is sent. Pass.
- II Apple frameworks: FamilyControls, ManagedSettings, DeviceActivity; no third-party code. The App Store
  needs Apple's entitlement (release risk, research R4). Pass, with that risk.
- III Shared core: the rules, deck and grading are in the kit and reuse word practice; the extensions are
  adapters. Pass.
- IV Test-first, no phone: `GateLedgerTests` and `GateCardTests` with a fake clock and an in-memory store;
  stand-ins for the simulator flow. The shield, picker and threshold are the unchecked adapters (phone). Pass.
- V YAGNI: no categories, no pause, no per-app time. One new kit hook (`prepare`) and one field
  (`fillWords`) on word practice. Pass.
- VI Fewest taps: 1 tap for the first meaning, 2 for the others; no tap to start. Pass.

## Layout

- `Packages/LiteracyKit/Sources/LiteracyKit/Gate/`: `Gate`, `GateLedger` (with `GateSettings`, `GateStats`).
- `Practice/Card.swift`, `PracticeSession.swift`: `fillWords`, `prepare()`, `Card.isRight`.
- `GateShield/`, `GateAction/`, `GateMonitor/`: the three extensions (`project.yml`, entitlements: Family
  Controls and the App Group).
- `App/Gate/`: `GateSetupView`, `GateAuthorization` (adapter), `GateBlocker` (adapter over ManagedSettings and
  DeviceActivity), stand-ins in `App/Testing/UITestProfile.swift`.
- `tools/test.sh` lists target folders at its fingerprint (about line 181) and at `build_hash` (about line 403):
  add the three extension folders to both.

## Latency budget (Story 2)

The card is on the shield as soon as it shows: the configuration extension reads one JSON value; unit test
`Gate.shield` reads no store (it runs with none). Each answer is one read-modify-write of the defaults. The
on-screen timings are not available in an extension; the first-frame time is a phone measurement (open).
