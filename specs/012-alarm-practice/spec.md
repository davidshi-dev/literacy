# Spec 012: Alarm Practice (Wake Up by Answering Cards)

**Status**: Draft idea, not clarified · Not met (0 of 4 stories met)
**Depends on**: word practice (sessions and checked cards).

An alarm clock that stops only once the user has answered some of their own word cards right.
Waking up is a routine everyone has, so practice happens daily without a study session, and a
half-awake brain still gets a short, real review.

**Decisions** (owner):
- The alarm runs word-practice sessions; it has no cards or scheduling of its own.
- The challenge starts at 5 cards and each snooze adds one.
- There is no give-up and no way to stop without practising; a user who keeps failing gets easier
  cards instead.

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed; what is not yet true or checked is
under **Open**.

## User Stories

### Story 1: Set an alarm (P1) · Not met

- The user sets alarms with a time, repeat days, a label and a sound, and turns each on or off.
- Alarms are listed with their next ring time.
- An alarm rings at its time even with the phone on silent, in a focus mode, after the app was
  closed or after a restart.

### Story 2: Stop the alarm by answering cards right (P1) · Not met

- Opening a ringing alarm shows a practice session of checked cards only (write the reading, choose
  the meaning), with large targets and no typing beyond the reading.
- The alarm keeps sounding until 5 cards are answered right.
- A wrong answer shows the right one and the next card comes; it does not count.
- Answers count as practice: they move each word's schedule and familiarity.
- Each alarm records when it rang, when it stopped, snoozes and cards answered.
- Targets:
  - The first card appears within 1 s of opening the ringing alarm.
  - Stopping takes no taps beyond the answers themselves.
  - No path stops the alarm without meeting the challenge (yes/no).

### Story 3: Snooze at the cost of one more card (P2) · Not met

- Snooze silences the alarm for 9 minutes and adds one card to the challenge, any number of times.

### Story 4: Never be stuck with a ringing phone (P2) · Not met

- After 3 wrong answers in a row the cards get easier, one step at a time: choose-the-meaning only,
  then better-known words, then two meanings instead of four. A right answer keeps the current step.
- Targets:
  - Answering at random, the challenge is met within 30 answers in 95% of simulated runs.

## Edge Cases

- To Learn list empty or too small → the dictionary's most common words fill the challenge.
- Two alarms ring at once → one challenge stops both.

## Assumptions

- Alarm settings and history stay on-device; the alarm sends nothing.
- The system's own alarm is unaffected.

## Platform Notes (iOS)

- Third-party alarms that sound through silent mode use AlarmKit (iOS 26). Whether its stop button
  can wait for the challenge is unconfirmed; if not, stopping without the challenge schedules the
  alarm again a minute later until it is met, as Alarmy does. Settle in `research.md` before
  planning. The ring is stood in for in simulator flows.
