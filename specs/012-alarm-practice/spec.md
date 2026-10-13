# Spec 012: Alarm Practice (Wake Up by Answering Cards)

**Status**: Draft idea, not clarified or approved. **Depends on**: word practice (sessions and
checked cards).

An alarm clock that stops only once the user has answered some of their own word cards right.
Waking up is a routine everyone has, so practice happens daily without a study session, and a
half-awake brain still gets a short, real review.

**Decisions** (owner):
- The alarm runs word-practice sessions; it has no cards or scheduling of its own.
- The challenge starts at 5 cards and each snooze adds one.
- There is no give-up and no way to stop without practising; a user who keeps failing gets easier
  cards instead.

## User Stories

- **US1 (P1) Set an alarm**: FR-001, FR-002.
- **US2 (P1) Stop the alarm by answering cards right**: FR-003–FR-008.
- **US3 (P2) Snooze at the cost of one more card**: FR-009.
- **US4 (P2) Never be stuck with a ringing phone**: FR-010, FR-011.

## Edge Cases

- To Learn list empty or too small → the dictionary's most common words fill the challenge.
- Two alarms ring at once → one challenge stops both.

## Requirements

| ID | Requirement |
|---|---|
| FR-001 | The user sets alarms with a time, repeat days, a label and a sound, and turns each on or off. |
| FR-002 | Alarms are listed with their next ring time. |
| FR-003 | An alarm rings at its time even with the phone on silent, in a focus mode, after the app was closed or after a restart. |
| FR-004 | Opening a ringing alarm shows a practice session of checked cards only (write the reading, choose the meaning). |
| FR-005 | The challenge is 5 cards answered right; the alarm keeps sounding until it is met. |
| FR-006 | Only right answers count; a wrong answer shows the right one and the next card comes. |
| FR-007 | Answers count as practice: they move the word's schedule and familiarity. |
| FR-008 | Cards use large targets and need no typing beyond the reading. |
| FR-009 | Snooze silences the alarm for 9 minutes and adds one card to the challenge, any number of times. |
| FR-010 | After 3 wrong answers in a row the cards get easier, one step at a time: choose-the-meaning only, then better-known words, then two meanings instead of four. A right answer keeps the current step. |
| FR-011 | Each alarm records when it rang, when it stopped, snoozes and cards answered. |

## Success Criteria

| ID | Criterion |
|---|---|
| SC-001 | The challenge's first card appears within 1 s of opening the ringing alarm. |
| SC-002 | Stopping takes no taps beyond the answers themselves. |
| SC-003 | No path stops the alarm without meeting the challenge (yes/no). |
| SC-004 | Answering at random, the challenge is met within 30 answers in 95% of simulated runs. |

## Assumptions

- Alarm settings and history stay on-device; the alarm sends nothing.
- The system's own alarm is unaffected.

## Platform Notes (iOS)

- Third-party alarms that sound through silent mode use AlarmKit (iOS 26). Whether its stop
  button can wait for the challenge is unconfirmed; if not, stopping without the challenge
  schedules the alarm again a minute later until it is met, as Alarmy does. Settle in
  `research.md` before planning. The ring is stood in for in simulator flows.
