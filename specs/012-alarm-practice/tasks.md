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
- [ ] T075 #168 A repeating alarm's backup re-armed on `ring(_:)` must not match today's ring again: the
  "didn't ring" notification shows only when that ring did not start. Test across a repeat day and a 23:59 alarm.
- [ ] T076 #167 Tapping an alarm warning or backup notification opens the Alarms tab, not Talk; only the daily
  reminder (013) opens Talk.
