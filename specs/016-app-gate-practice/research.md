# Research 016: App Gate Practice

Checked 2026-11-08 against the iOS SDK headers and Apple's documentation, and by a probe on the iOS 27 simulator
(R8). Nothing the simulator lacks is claimed as met: those points are phone checks.

## R1 The gate is a Screen Time shield with this app's content and buttons

- **Decision**: Family Controls with `.individual` authorization picks the apps (`FamilyActivityPicker`);
  `ManagedSettingsStore.shield.applications` blocks them; a **ShieldConfigurationDataSource** extension draws the
  blocking screen (the word, "Does it mean …?", the count left) and a **ShieldActionDelegate** extension
  receives its buttons. The shield cannot open this app, so the card is answered on the shield itself.
- **Buttons**: Yes is the primary button and No the secondary one (no submenu, one tap each). The action handler
  returns `.defer`, which redraws the shield, so the next card replaces the answered one.
- **Rationale**: the earlier plan (a Shortcuts automation per app that runs an App Intent) needs a hand-made
  automation per app and a deleted one silently ungates the app. A shield blocks at the system level and has
  no way round the cards.
- **Alternatives**: Shortcuts automation (superseded, above); a shield that opens the app via a notification
  (two taps, delivery delays).
- **Cost**: a shield cannot run SwiftUI, only draw a configuration (title, subtitle, icon, two buttons), so all
  card content is plain text.

## R2 The shield extensions get no store; the card is prepared ahead

- **Decision**: the configuration extension must return fast and cannot afford a SwiftData open. The app
  prepares a **deck** of cards (`GatePreparer`, as many as each gated app's count needs for the opens still ahead today: its open in progress and the next two) into the App Group defaults; the extensions only read
  the first one (`Gate.shield`) and, on a tap, grade it, count it and drop it (`Gate.answer`). Answers are
  queued (`gate.pending`) and the app records them as practice (`Gate.recordPractice`) when it next runs.
- **Refill**: the app refills when it becomes active and when it records the queue, whenever fewer cards
  are prepared than the gated apps need. When the prepared cards run out, the asked ones come again reshuffled, never the same card twice in a row.
- **Open (phone)**: whether the action extension may run the refill itself (open the store off the main
  thread inside its time limit); until measured, the deck covers three opens (5, 10, 15) per app before the app
  must run.

## R3 Re-blocking when the allowed time ends: a usage threshold

- **Decision**: a pass lifts the shield for the app (`shield.applications` minus its token) and starts a
  `DeviceActivityCenter` monitor for that app with one `DeviceActivityEvent` whose usage threshold is the
  allowed time. The monitor extension's `eventDidReachThreshold` shields the app again.
- **Why not the interval**: `intervalDidEnd` is unusable here (a schedule must be at least 15 minutes, and the
  allowed time may be 5), so the threshold is the end of the allowed time. The schedule is the whole day,
  started afresh at each pass (a repeating all-day interval), one activity name per app, at most 20 activities
  at once: a 21st gated app cannot be monitored (setup says so).
- **Midnight**: the gate state (`GateLedger`) resets by the calendar day; an app open across midnight keeps
  its `allowedUntil` (spec edge case) and its threshold keeps counting.
- **Open (phone)**: how late the system fires a usage threshold, and that a threshold covers an app already in
  use (spec Story 2 Open).
- **Simulator (R8)**: usage thresholds above 0 never fire there, so re-blocking timing is a phone check.

## R4 Authorization, tokens and release risk

- **Authorization**: `AuthorizationCenter.shared.requestAuthorization(for: .individual)`. A refused or
  withdrawn permission is `.denied`/`.notDetermined` in `authorizationStatus`; setup shows "gating is off"
  and why, with a button to ask again.
- **Tokens**: `ApplicationToken` is `Codable`, opaque and not readable. The app keys the kit's state by a
  string derived from the encoded token (`GateAppKey`); the kit never sees a token. iOS 26.5 can expire a
  token: a gated app whose token no longer matches comes back as a new app, with a count of 5.
- **Entitlement**: a development install needs no Apple approval for Family Controls; an App Store build needs
  Apple's Family Controls (distribution) entitlement, which is not guaranteed (release risk, spec Platform Notes).
- **Simulator (R8)**: `.individual` authorization works; the picker lists categories but no apps.

## R5 The cards reuse word practice

- **Decision**: `GatePreparer` builds a `PracticeSession` of choose-the-meaning cards with 4 meanings (the
  `meanings` option) and asks it to `prepare()` cards without asking them. Each becomes a yes/no card: half (in an order the
  shuffle sets) show the right meaning, the others the first wrong choice practice drew. Grading is `Card.isRight`, the same
  check `PracticeSession.choose` uses, and answers are recorded by the store's `record` as every practice answer
  is (so familiarity and schedule move). To Learn words come first (most due); a short list is filled with
  the month's word-of-the-hour set (`SessionConfiguration.fillWords`), then with common words so a first
  install with an empty set still blocks with a card. Words of the set and common words are never recorded.

## R6 What Story 3 counts

- **Decision**: *gates passed* (an app opened by reaching its count) and *cards answered* (every answer on
  the blocking screen, right or wrong), per day, for today and this calendar week; the last 14 days are kept.
  Not counted: a block shown and left, and answers to cards in the stand-in flows.

## R7 Not decided by the spec (owner to confirm)

- Right answers toward an open that was left half way are kept until the pass or midnight (the screen shows
  "3 more", not "5 more", on coming back). Spec says nothing; counting from the start each time would make
  leaving the screen free to retry for easier cards.
- A wrong answer repeats no card; the next card is a different word.
- The submenu needed iOS 26.4; Yes and No do not. Setup still says gating needs 26.4 (the spec's edge case) until the owner
  decides whether the gate may run on 26.1.

## R8 What the iOS 27 simulator does (probe, 2026-11-08)

- Works: `.individual` authorization (three system sheets, answered by coordinate taps only); App Group
  sharing between the app and the DeviceActivityMonitor extension.
- Does not: `FamilyActivityPicker` lists categories but no apps, so no application token exists; shields never
  render and the ShieldConfiguration and ShieldAction extensions never run; a shield applied with an app in
  front does not cover it; usage thresholds above 0 never fire.
- **Consequence**: the shield card, the button press, the `.defer` redraw, covering an app at once and the
  re-block timing are phone checks. Simulator flows stand in for authorization, the picker (a fixed list of
  app keys), the shield store (records what would be shielded), the threshold (a test button ends the allowed
  time) and the shield card (a test screen renders the same `Gate.shield` configuration the extension would
  draw, and its buttons call `Gate.answer`). The extension's own mapping from `Gate.shield` to
  title/subtitle/buttons is a pure function in the kit-side adapter, shared by the extension and the test screen.
