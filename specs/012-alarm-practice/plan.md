# Plan 012: Alarm Practice

## Approach

- `AlarmChallenge` in LiteracyKit (`Alarm/`): the count still needed (5 plus one per snooze), the
  difficulty step and wrong-answer streak (research R3), and the `SessionConfiguration` for the next
  card. It owns a word-practice `PracticeSession` (checked kinds only, filled from common words when
  the list is short) and reports met when the count reaches zero.
- `AlarmSettings`: the alarms (time, repeat days, label, on/off; locked while a challenge is pending) in the shared defaults;
  `AlarmHistory`: one record per ring (rang, stopped, snoozes, cards answered), last 100 kept.
- `AlarmScheduling` protocol; `SystemAlarmScheduler` is the thin AlarmKit adapter (research R1, R2):
  schedule, follow-up, snooze, cancel. A `FakeAlarmScheduler` stands in on the simulator
  (`-uitest-alarm ring` makes an alarm ring at launch).
- App: an alarm button in `App/BottomBar/BottomBar.swift`; `App/Alarm/AlarmListView` (alarms with next ring time, edit sheet, toggle/edit/delete disabled with the reason while a challenge is pending, a notice when alarm permission is refused), `AlarmChallengeView`
  (large-target cards from word practice's card views, count left, snooze), opened by the alert's
  "Answer" button through an App Intent.

## Constitution Check

- I On-device: alarms and history stay on the phone; nothing is sent. Pass.
- II Apple frameworks: AlarmKit, App Intents, SwiftUI. Pass.
- III Shared core: the challenge and difficulty are in the kit and reuse word practice's session; the
  AlarmKit adapter is the only unchecked code. Pass.
- IV Test-first, no phone: `AlarmChallengeTests` (count, snooze, steps, random answerer),
  `AlarmSchedulerTests` against the fake; a simulator flow with `-uitest-alarm ring`. Pass.
- V YAGNI: no custom challenges, no sleep tracking. Pass.
- VI Fewest taps: the challenge opens from the alert in one tap; stopping needs only the answers.
  Pass.

## Layout

- `Packages/LiteracyKit/Sources/LiteracyKit/Alarm/`: `AlarmChallenge`, `AlarmSettings`,
  `AlarmHistory`, `AlarmScheduling`.
- `App/Alarm/`: `SystemAlarmScheduler`, `AlarmListView`, `AlarmEditView`, `AlarmChallengeView`,
  `AnswerAlarmIntent`.
- A widget extension target for the alarm's live presentation, as AlarmKit requires (`project.yml`).
- `App/Testing/UITestProfile.swift`: `FakeAlarmScheduler`, `-uitest-alarm`.
