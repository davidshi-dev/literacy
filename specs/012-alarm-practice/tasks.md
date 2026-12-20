# Tasks 012: Alarm Practice

Finished tasks are in git history. Phone notes are in `quickstart.md` (advisory).

## Story 5: an alarm can't be missed without warning

Unit A (kit only, no simulator):
- [x] T070 `AlarmCoordinator.check()`: problems per on alarm (permission off, not registered), in the serialized tail;
  tests with the fake scheduler, including that it runs off the main actor.
- [x] T071 `AlarmNotifying` + fake: backup set with each schedule, removed with each cancel and on `ring(_:)`
  (repeating alarms get the next one); one warning per alarm and problem until it clears; tests.
- [x] T072 `testRing(alarmID:)`: rings in 10 s through the challenge; test that one right answer stops it (T072b).

- [x] T072b A test ring is met by one right card (owner, 2026-11-28); today it needs 5. Test.

Unit B (app, simulator; after A):
- [x] T073 `UserNotificationAlarmNotifier`; notification permission on first save; wiring in `AlarmServices`
  (check at launch, tab open, save).
- [x] T074 `AlarmListView` problem row with its fix, notifications-off line; "Test ring" in `AlarmEditView`;
  `FakeAlarmNotifier` and `-uitest-alarm unregistered|permission-off` in `UITestProfile`; flows in
  `AlarmFlowsUITests` for the warning, the fix and the test ring.

Fixes (app differs from Story 5):
- [x] T075 #168 A repeating alarm's backup re-armed on `ring(_:)` must not match today's ring again: the
  "didn't ring" notification shows only when that ring did not start. Test across a repeat day and a 23:59 alarm.
- [x] T076 #167 Tapping an alarm warning or backup notification opens the Alarms tab, not Talk; only the daily
  reminder (013) opens Talk.

Story 3 re-ring chain (#150, owner 2026-12-12):
- [x] T077 Kit: `AlarmCoordinator` sets 6 re-rings (ring + 10, 20 … 60 min: `reRingStep` = 1-minute sound + 9-minute snooze) when
  an alarm is scheduled or found held, through `AlarmScheduling.scheduleReRings/cancelReRings`; opening the cards cancels
  them (a repeating alarm gets its next chain); a new ring record opened with re-rings already due counts one snooze
  each (+5 cards). Tests first.
- [x] T078 App: `SystemAlarmScheduler` sets the chain with deterministic ids (AlarmKit), cancels it; the app's own
  1-minute alarm sound so the ring falls silent when it ends. `tools/build_alarm_sound.py` makes it (licence line in `docs/LICENSES.md`).

## Story 3 rework (#177, owner 2026-12-20)

Unit C (kit only, no simulator):
- [x] T079 `AlarmCoordinator`: until met, the next ring plus 6 backups (every `reRingStep`) are always held; Stop, snooze,
  answers and closing move them later, only `met()` clears them (no `dropReRings` on open or Stop). Cards are added per
  ring that sounds again, not at Stop or snooze. A ring whose challenge was met never starts a new one (stale
  `alerting`). Diagnostics lines carry the date; each ring set, moved and cleared is logged. Tests first.

Unit D (app, simulator; after C):
- [ ] T080 `SystemAlarmScheduler`: each held ring gets its own system id (no reused follow-up id); `StopAlarmIntent` does not
  open the app; the alert tap opens the cards; snooze button label without "5 more cards"; the first card does not wait on holding the 7 rings
  (`AlarmCoordinator.ring` awaits it before `begin()` today). Flows in `AlarmFlowsUITests`.
