# Tasks 012: Alarm Practice

Finished tasks are in git history. Phone notes are in `quickstart.md` (advisory).

## Story 5: an alarm can't be missed without warning

Unit A (kit only, no simulator):
- [x] T070 `AlarmCoordinator.check()`: problems per on alarm (permission off, not registered), in the serialized tail;
  tests with the fake scheduler, including that it runs off the main actor.
- [x] T071 `AlarmNotifying` + fake: backup set with each schedule, removed with each cancel and on `ring(_:)`
  (repeating alarms get the next one); one warning per alarm and problem until it clears; tests.
- [x] T072 `testRing(alarmID:)`: rings in 10 s through the challenge; test that one right answer stops it (T072b).

- [ ] T072b A test ring is met by one right card (owner, 2026-11-28); today it needs 5. Test.

Unit B (app, simulator; after A):
- [ ] T073 `UserNotificationAlarmNotifier`; notification permission on first save; wiring in `AlarmServices`
  (check at launch, tab open, save).
- [ ] T074 `AlarmListView` problem row with its fix, notifications-off line; "Test ring" in `AlarmEditView`;
  `FakeAlarmNotifier` and `-uitest-alarm unregistered|permission-off` in `UITestProfile`; flows in
  `AlarmFlowsUITests` for the warning, the fix and the test ring.
