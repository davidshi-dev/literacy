# Tasks 012: Alarm Practice

**Input**: `spec.md`, `plan.md`, `research.md` (R1–R3), `data-model.md`.
**Order**: test first for every LiteracyKit task (a failing test, then the code). Work in the
`012-alarm-practice` worktree. Paths are from the repo root; `Kit` = `Packages/LiteracyKit/Sources/LiteracyKit`
and `KitTests` = `Packages/LiteracyKit/Tests/LiteracyKitTests`. Tick a task off as it lands.

## Unit A: the alarm core in the kit (no simulator)

- [x] `KitTests/Alarm/AlarmChallengeTests.swift`, then `Kit/Alarm/AlarmChallenge.swift` (Story 2, 3, 4;
  R3): needs 5 right answers, a wrong one doesn't count, each snooze adds one, met at zero; three wrong in
  a row moves one difficulty step (choose-meaning only, best-known first, two meanings), a right answer
  resets the streak and keeps the step; each step is a word-practice `SessionConfiguration` of checked
  kinds only, filled from common words when the list is short; answers are recorded through the session
- [x] In `AlarmChallengeTests`: a seeded random answerer over 1,000 challenges meets the challenge within
  30 answers in at least 95% of runs (Story 4 target)
- [x] `KitTests/Alarm/AlarmSettingsTests.swift`, then `Kit/Alarm/AlarmSettings.swift` (Story 1): alarms
  (time, repeat days, label, on/off) saved in the shared defaults; next ring time from a `Clock`, once and
  weekly; an alarm with a pending challenge cannot be turned off, edited or deleted, and says why
- [x] `KitTests/Alarm/AlarmHistoryTests.swift`, then `Kit/Alarm/AlarmHistory.swift` (Story 2): one ring
  record (rang, stopped, snoozes, cards answered and right), last 100 kept
- [x] `Kit/Alarm/AlarmScheduling.swift` protocol (schedule, follow-up, snooze, cancel) and an
  `AlarmCoordinator` tested against a fake (`KitTests/Alarm/AlarmCoordinatorTests.swift`) (Story 2, 3;
  R2): a ring schedules the one-minute follow-up before anything else; stop without the challenge leaves
  it; snooze moves it to 9 minutes and adds a card; meeting the challenge cancels it last and stops every
  alarm ringing at once (edge case); a refused permission schedules nothing and reports it

## Unit B: the app (simulator)

- [x] `project.yml`: the alarm usage description and the widget extension target AlarmKit needs for its
  live presentation (R1)
- [x] `App/Alarm/SystemAlarmScheduler.swift`: the AlarmKit adapter for `AlarmScheduling`, default sound,
  a stop intent that schedules the follow-up, an "Answer" secondary button opening `AnswerAlarmIntent` (R1, R2)
- [x] `App/Testing/UITestProfile.swift`: `FakeAlarmScheduler` and `-uitest-alarm ring` (an alarm rings at
  launch)
- [x] An alarm button in `App/BottomBar/BottomBar.swift`; `App/Alarm/AlarmListView` and `AlarmEditView`
  (Story 1): next ring times, toggle/edit/delete disabled with the reason while pending, a notice with the
  setting when permission is refused
- [x] `App/Alarm/AlarmChallengeView` (Story 2, 3): large-target cards from word practice's card views, the
  count left, snooze; the first card within 1 s (timing logged on the debug timings line)
- [x] A simulator flow `AlarmFlowsUITests` (Story 1, 2, 3): set an alarm and see its next ring time; a ring
  opens the challenge, 5 right answers stop it, a wrong one shows the answer; snooze adds a card; the
  list blocks turning off a pending alarm; accessibility audit at default and large type

## Fix: Answer, Stop and the alert tap always reach the cards (owner 2026-10-31, #66)

- [x] [Story 2] The minute before ringing again starts when the first card is on screen, not when Answer runs (unit: the follow-up is rescheduled at first card; a slow start never uses up the minute)
- [x] [Story 2] The app shows the challenge whenever it becomes active while a challenge is unmet, not only from the Answer intent (simulator: open the app plainly while the stand-in rings → cards show)
- [x] [Story 3] Stop and a tap of the alert snooze and open the app on the cards (stop intent opens the app; simulator through the stand-in)
- [x] [Story 2, Story 3] Timed alarm log lines (Answer/Stop intent run, silence scheduled, first card shown, next ring) in the App Group log, for the phone check
- [ ] Open (phone): Answer after a slow cold launch or unlock never rings before a minute after the first card; Stop and the alert tap open the cards; watch Answer opens the cards on the phone


## Change: each snooze or Stop adds 5 cards (owner 2026-11-08)

- [ ] [Story 3] Snooze and Stop add 5 cards, not 1 (unit: the kit's challenge count goes 5, 10, 15; simulator: `AlarmFlowsUITests` snooze case shows the new count and how many snoozing added)
