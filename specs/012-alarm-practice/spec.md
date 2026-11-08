# Spec 012: Alarm Practice (Wake Up by Answering Cards)

**Status**: Implemented · Partly met (1 of 4 stories met)
**Depends on**: word practice (sessions and checked cards).

An alarm clock that stops only once the user has answered some of their own word cards right.
Everyone wakes up every day, so practice happens daily without a study session, and a
half-awake brain still gets a short, real review.

**Decisions** (owner):
- The alarm runs word-practice sessions; it has no cards or scheduling of its own.
- The challenge starts at 5 cards and each snooze adds 5.
- There is no give-up and no way to stop without practising; a user who keeps failing gets easier
  cards instead.
- Stopping the ringing from outside the app before the challenge is met is a snooze: 9 minutes and
  5 more cards, and the app opens on the cards.
- The alarm is silent while its cards are answered; a minute without an answer, or a minute after
  the cards are closed, it rings again.
- Alarms play the phone's default alarm sound; there is no sound choice.
- Alarms have their own button in the main screen's bottom bar.

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed; what is not yet true or checked is
under **Open**.

## User Stories

### Story 1: Set an alarm (P1) · Partly met

- An alarm button in the main screen's bottom bar opens the alarm list.
- The user sets alarms with a time, repeat days and a label, and turns each on or off.
- Alarms are listed with their next ring time.
- An alarm the system refuses to set is listed as not set, with a way to try again; the failure is logged.
- An alarm rings at its time with the default alarm sound, even with the phone on silent, in a focus
  mode, after the app was closed or after a restart.
- While an alarm is ringing or will ring again because its challenge is not met, it cannot be turned
  off, edited or deleted, and the list says why.

**Open**: set, list, lock and the refused-permission notice are built and covered by `AlarmFlowsUITests` against the
stand-in. The AlarmKit adapter, its widget extension and the Stop and Answer intents are written but only compile-checked:
that an alarm sounds through silent mode and a restart, and that the Answer button opens the app from the lock screen,
are phone checks (research R2 "To verify first"). An alarm the system refuses to set is listed as not set with Try again, and
the refusal is reported to telemetry: `AlarmFlowsUITests` test02b and the kit tests `aRefusedScheduleIsMarkedAndReported` and
`tryingAgainRetriesARefusedFollowUpOfAPendingAlarm`. The list audits (labels, hit regions, clipped text) at the default size
and at XXXL, and on the edit sheet; a locked alarm's reason is also the hint of its dimmed controls.

### Story 2: Stop the alarm by answering cards right (P1) · Partly met

- Opening a ringing alarm shows a practice session of checked cards only (write the reading, choose
  the meaning), with large targets and no typing beyond the reading.
- The alarm falls silent when its cards open and stays silent while they are answered. It rings again
  a minute after the last answer (or after the first card appears) and a minute after the cards are
  closed, as many times as it takes, until 5 cards are answered right. Time spent launching or
  unlocking before the first card appears never counts toward that minute.
- Answer opens the challenge screen at once; it shows the first card as soon as it is ready.
- Opening the app in any way while a challenge is unmet shows the challenge.
- A wrong answer shows the right one and the next card comes; it does not count.
- Its cards offer practice's hint (011 Story 9); a right answer after a hint counts (owner 2026-11-03).
- Answers count as practice: they move each word's schedule and familiarity.
- Each alarm records when it rang, when it stopped, snoozes and cards answered.
- Targets:
  - The first card appears within 1 s of opening the ringing alarm.
  - Stopping takes no taps beyond the answers themselves.
  - No path silences the alarm for more than 9 minutes without meeting the challenge, and each 9-minute
    silence adds 5 cards (yes/no).

**Open**: the minute counted from the first card (the kit's `cardShown`, called as the first card shows) and the cards on any opening (launch, the app coming to the front, a ring while it runs, Stop) are built and covered by the kit tests and `AlarmFlowsUITests` test06; that a slow cold launch or unlock never rings before a minute after the first card, and that the real alarm service stops only an alerting alarm (it no longer stops the freshly scheduled follow-up), are phone checks. The rest is built and covered by `AlarmFlowsUITests` test04 and test05 and the kit tests; opening the app or the alarm list while an alarm rings no longer reschedules (and so cancels) it (#52; kit test `rescheduleAllLeavesAPendingAlarmAlone`); the 1 s first card is held only for starting the session: the timing leaves out scheduling the follow-up and the app's launch from the alert, and is unmeasured on the phone (the debug timings line shows `first card N ms`).

### Story 3: Snooze at the cost of 5 more cards (P2) · Not met

- Snooze silences the alarm for 9 minutes and adds 5 cards to the challenge, any number of times.
- Stopping the ringing on the alert (the system Stop), or tapping the alert, is a snooze and opens the
  app on the cards.
- The challenge screen says how many cards snoozing and stopping added.
- Closing the cards after a snooze keeps the snooze; an answer ends it.

**Open**: the 5 cards per snooze or Stop are built and covered by the kit tests; the `AlarmFlowsUITests` test05 and test07 expectations are updated but were not run (no free simulator). the Stop intent snoozes and opens the app on the cards (kit tests; `AlarmFlowsUITests` test07 through the stand-in). Opened that way after the app was killed, the screen still says how many cards snoozing and stopping added (the kit takes the count from the open history record; kit tests). That the system Stop runs the intent, that the alert tap runs it or opens the app, and that the app silencing the alarm itself does not, are phone checks; the app group's `Library/Diagnostics.log` has timed `alarm` lines (intent run, follow-up and its time, silence, first card) for them.

### Story 4: Never be stuck with a ringing phone (P2) · Met

- After 3 wrong answers in a row the cards get easier, one step at a time: choose-the-meaning only,
  then better-known words, then two meanings instead of four. A right answer keeps the current step.
- Targets:
  - Answering at random, the challenge is met within 30 answers in 95% of simulated runs.

**Open**: none.

## Edge Cases

- To Learn list empty or too small → the dictionary's most common words fill the challenge.
- Two alarms ring at once → one challenge stops both.
- The user has not allowed the app to set alarms → the alarm list says alarms cannot ring and offers
  the setting; nothing is scheduled.

## Assumptions

- Alarm settings and history stay on-device; the alarm sends nothing.
- The system's own alarm is unaffected.

## Platform Notes (iOS)

- A paired watch shows the ringing alarm with its buttons; the watch has no alarm API, so its Answer
  and Stop run on the phone and open the cards there (a phone check). Answering on the wrist is watch practice's.
- Alarms that sound through silent mode and focus use AlarmKit (iOS 26). Since iOS 26.1 its Stop
  button is drawn by the system and cannot be hidden or delayed, but the app's stop intent runs when
  it is pressed: that intent snoozes the alarm (9 minutes, 5 more cards) until the challenge is met. A
  secondary "Answer" button opens the app on the challenge. The ring is stood in for in simulator
  flows.
