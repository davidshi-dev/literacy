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
- App: the Alarms tab in `App/BottomBar/BottomBar.swift`; `App/Alarm/AlarmListView` (alarms with next ring time, edit sheet, toggle/edit/delete disabled with the reason while a challenge is pending, a notice when alarm permission is refused), `AlarmChallengeView`
  (large-target cards from word practice's card views, count left, snooze), opened by the alert's
  "Answer" button through an App Intent.

### Story 5: an alarm can't be missed without warning

- `AlarmScheduling` gains `permissionGranted() async -> Bool` (no prompt) and the held-alarm check reuses `holds`.
  `AlarmCoordinator.check()` returns each on alarm's problem (`permissionOff`, `notRegistered`); it runs inside the
  coordinator's serialized tail, off the main actor, at launch, on Alarms tab open and after every save.
- `AlarmNotifying` protocol (kit): `warn(alarm:, problem:)`, `scheduleBackup(alarmID:, at:)` (ring time + 1 min,
  repeating on the alarm's days), `removeBackup(alarmID:)`, `requestPermission() -> Bool`, `permissionGranted()`.
  `scheduleAll` sets each alarm's backup with its schedule and removes it with its cancel; `ring(_:)` removes the
  backup of each ringing alarm and sets the next one for a repeating alarm. A warning is sent once per alarm and
  problem until the problem clears (kept in `AlarmSettings`).
- Test ring: `AlarmCoordinator.testRing(alarmID:)` schedules a one-off follow-up 10 s ahead on that alarm's id, so it
  rings and stops through the same challenge, met by one right card; it marks the ring as a test so meeting it
  leaves the alarm as it was.
- App: `UserNotificationAlarmNotifier` (`UNUserNotificationCenter`, local only) in `App/Alarm/`; the notification
  permission is asked on the first save (`AlarmEditView`). `AlarmListView` shows the problem under the alarm with a
  fix (Settings link or "Try again"), and a line when notifications are off. "Test ring" sits in `AlarmEditView`.
  `FakeAlarmNotifier` in `UITestProfile` records calls; `-uitest-alarm unregistered` / `permission-off` set up a
  problem.
- Known limit: if the app is not running when the alarm rings, the backup is removed only when Stop or Answer runs
  the app's intent, so a ring left unanswered past a minute also shows the backup. Phone check.

## Constitution Check

- I On-device: alarms and history stay on the phone; nothing is sent. Pass.
- II Apple frameworks: AlarmKit, App Intents, SwiftUI. Pass.
- III Shared core: the challenge and difficulty are in the kit and reuse word practice's session; the
  AlarmKit adapter is the only unchecked code. Pass.
- IV Test-first, no phone: `AlarmChallengeTests` (count, snooze, steps, random answerer),
  `AlarmSchedulerTests` against the fake; a simulator flow with `-uitest-alarm ring`. Pass.
- V YAGNI: no custom challenges, no sleep tracking. Pass.
- Story 5: notifications are local (UserNotifications), nothing is sent; one new permission, asked on first save. Pass.
- VI Fewest taps: the challenge opens from the alert in one tap; stopping needs only the answers.
  Pass.

## Layout

- `Packages/LiteracyKit/Sources/LiteracyKit/Alarm/`: `AlarmChallenge`, `AlarmSettings`,
  `AlarmHistory`, `AlarmScheduling`.
- `App/Alarm/`: `SystemAlarmScheduler`, `AlarmListView`, `AlarmEditView`, `AlarmChallengeView`,
  `AnswerAlarmIntent`.
- A widget extension target for the alarm's live presentation, as AlarmKit requires (`project.yml`).
- `App/Testing/UITestProfile.swift`: `FakeAlarmScheduler`, `-uitest-alarm`.
