# Spec 011: Alarm Practice (Wake Up by Answering Cards)

**Status**: Draft idea, not clarified or approved.
**Depends on**: 010-word-practice (sessions and checked cards).

An alarm clock that only stops once the user has answered a few of their own word cards
correctly. Waking up is a routine everyone has, so practice happens daily without a study session,
and a half-awake brain still gets a short, real review.

**Decisions** (owner):
- The alarm uses 010-word-practice sessions; it does not have its own cards or scheduling.
- The challenge starts at 5 cards and each snooze adds one.
- There is no give-up and no way to stop without practising; a user who keeps failing gets easier
  cards instead.

## User Stories

- **US1 (P1) Set an alarm**: FR-001–FR-003.
- **US2 (P1) Stop the alarm by answering cards right**: FR-004–FR-008.
- **US3 (P2) Snooze at the cost of one more card**: FR-009.
- **US4 (P2) Never be stuck with a ringing phone**: FR-010, FR-011.

## Edge Cases

- To Learn list empty or too small → the alarm uses the dictionary's most common words instead.
- Phone silent or in a focus mode → the alarm still sounds, as the system alarm does.
- App closed or phone restarted since the alarm was set → the alarm still rings.
- Two alarms ring at once → one challenge stops both.

## Requirements

- **FR-001**: The user sets alarms with a time, repeat days, a label and a sound, and can turn each
  on or off.
- **FR-002**: The challenge is 5 cards answered right.
- **FR-003**: Alarms are listed in the app with their next ring time.
- **FR-004**: When an alarm rings, opening it shows a 010-word-practice session of checked cards
  only (write the reading, choose the meaning).
- **FR-005**: The alarm keeps sounding until the challenge is met; answering lowers nothing but
  the count left.
- **FR-006**: Only right answers count; a wrong answer shows the right one and the next card
  comes.
- **FR-007**: Answers count as practice: they move the word's schedule and familiarity like any
  session.
- **FR-008**: Cards are large and need no typing beyond the reading, so they work half-awake.
- **FR-009**: Snooze silences the alarm for 9 minutes and adds one card to the challenge; it can
  be used any number of times.
- **FR-010**: After 3 wrong answers in a row, the next cards get easier: choose-the-meaning only,
  then words at higher familiarity, then two choices instead of four. A right answer keeps the
  current level. There is no other way to stop the alarm.
- **FR-011**: A stopped alarm records when it rang, when it stopped, and cards answered.

## Success Criteria

- **SC-001**: An alarm rings at its time in 100% of 20 test nights, including silent mode and
  after a restart.
- **SC-002**: A 5-card challenge takes ≤ 90 s for a typical user.
- **SC-003**: The alarm cannot be stopped without meeting the challenge (yes/no).
- **SC-004**: A user answering at random still stops the alarm within 5 minutes, through easier cards.

## Assumptions

- Alarm data and history stay on-device; the alarm sends nothing.
- The system's own alarm keeps working; this alarm is separate from it.

## Platform Notes (iOS)

- Third-party alarms that break through silent mode exist from iOS 26 (AlarmKit). Whether the
  system's stop button can wait for the challenge is unconfirmed; if not, stopping without the
  challenge re-schedules the alarm a minute later until the challenge is met (as Alarmy's
  "wake-up check" does). Settle in `research.md` before planning.
