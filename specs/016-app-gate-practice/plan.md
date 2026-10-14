# Plan 016: App Gate Practice

## Approach

- `GateWindow` in LiteracyKit (`Gate/`): per gated app, when its open window ends; decides "pass" or
  "gate" for a given time, honours today's pause, and lets one passed gate open all gated apps for the
  window. `GateSettings` (cards per gate, window length, pause, the gated apps' names and schemes) and
  `GateStats` (gates passed, cards answered by day) in the shared defaults.
- `AnswerCardsIntent` (App Intent, research R1): takes the app's name; returns immediately inside the
  window, else continues in the foreground on `GateView`, which runs a word-practice session of the
  chosen length. Answering every card opens the window and continues to the app (R2); "Not now" closes.
- Empty list: `GateView` shows the daily word for 5 s (needs the daily word built first; until then,
  how to collect words).
- Setup: a gate step listing chosen apps with "Add automation" instructions and a link into Shortcuts.

## Constitution Check

- I On-device: which apps are gated and when they opened stay on the phone. Pass.
- II Apple frameworks: App Intents and Shortcuts automations; no Family Controls. Pass.
- III Shared core: window logic and stats in the kit; cards from word practice. Pass.
- IV Test-first, no phone: `GateWindowTests` with a fake clock; a simulator flow runs the intent in code
  (`-uitest-intent answer-cards <app>`, like the capture intent stand-in). The automation itself is the
  unchecked adapter. Pass.
- V YAGNI: no blocking without the automation, no categories. Pass.
- VI Fewest taps: 2 answers and 1 tap to continue. Pass.

## Layout

- `Packages/LiteracyKit/Sources/LiteracyKit/Gate/`: `GateWindow`, `GateSettings`, `GateStats`.
- `App/Gate/`: `AnswerCardsIntent`, `GateView`, `GateSetupView`.
- `App/Testing/UITestProfile.swift`: `-uitest-intent answer-cards`.
