# Spec 012: Alarm Practice (Wake Up by Answering Cards)

**Status**: Approved · Partly met (3 of 5 stories met)
**Depends on**: word practice (sessions and checked cards).

An alarm clock that stops only once the user has answered some of their own word cards right.
Everyone wakes up every day, so practice happens daily without a study session, and a
half-awake brain still gets a short, real review.

**Decisions** (owner):
- The alarm runs word-practice sessions; it has no cards or scheduling of its own.
- The challenge starts at 5 cards and each time the alarm rings again before it is met adds 5 (owner, 2026-12-20, #177).
- There is no give-up and no way to stop without practising; a user who keeps failing gets easier
  cards instead.
- The alert's Stop is a snooze: 9 minutes of quiet, the app does not open. Tapping the alert opens the cards
  (owner, 2026-12-20, #177).
- The alarm is silent while its cards are answered; a minute without an answer, or a minute after
  the cards are closed, it rings again.
- Alarms play the app's own alarm sound, about 1 minute long; there is no sound choice (owner, 2026-12-12).
- Alarms are a tab of the bottom bar (002).

## User Stories

### Story 1: Set an alarm (P1) · Met

- The Alarms tab of the bottom bar shows the alarm list.
- The user sets alarms with a time, repeat days and a label, and turns each on or off.
- Alarms are listed with their next ring time.
- An alarm the system refuses to set is listed as not set, with a way to try again; the failure is logged.
- An alarm rings at its time with the app's alarm sound, even with the phone on silent, in a focus
  mode, after the app was closed or after a restart.
- While an alarm is ringing or will ring again because its challenge is not met, it cannot be turned
  off, edited or deleted, and the list says why.

**Open:** phone checks: an alarm sounds through silent mode and a restart, and the Answer button opens the app from the
lock screen. The system alarm adapter, its widget extension and the Stop and Answer intents are only compile-checked.

### Story 2: Stop the alarm by answering cards right (P1) · Met

- Opening a ringing alarm shows a practice session of checked cards only (write the reading, choose
  the meaning), with large targets and no typing beyond the reading.
- The alarm falls silent when its cards open and stays silent while they are answered. It rings again
  a minute after the last answer (or after the first card appears) and a minute after the cards are
  closed, as many times as it takes, until 5 cards are answered right. Time spent launching or
  unlocking before the first card appears never counts toward that minute.
- Answer opens the challenge screen at once; it shows the first card as soon as it is ready.
- Opening the app in any way while a challenge is unmet shows the challenge.
- A wrong answer shows the right one and the next card comes; it does not count.
- Its cards offer practice's hint (011 Story 9); a right answer after a hint counts.
- Its cards and hint carry practice's sentence controls: delete the sentence (001 Story 12), Report word (008
  Story 2) and Feedback (011). None counts as an answer, and the ringing rules above are unchanged.
- Answers count as practice: they move each word's schedule and familiarity.
- A word answered on the blocking screen (016) is not asked here until it is next due: answers given there
  are saved before the alarm chooses its cards. The easier cards that follow wrong answers ignore due dates and
  can repeat such a word; so can filler words that are not in the user's list.
- Each alarm records when it rang, when it stopped, snoozes and cards answered.
- Targets:
  - The first card appears within 1 s of opening the ringing alarm.
  - Stopping takes no taps beyond the answers themselves.
  - No path silences the alarm for more than 9 minutes without meeting the challenge, and each ring after the
    first adds 5 cards (yes/no).

**Open:** phone checks: a slow cold launch or unlock never rings before a minute after the first card, and the real
alarm service stops only an alerting alarm. The 1 s first card is held only for starting the session (it leaves out
scheduling the follow-up and the launch from the alert) and is unmeasured on the phone.

### Story 3: Snooze, and every ring again costs 5 more cards (P2) · Not met

- Snooze (in the app) and the alert's Stop each silence the alarm for 9 minutes, any number of times. Stop does
  not open the app; tapping the alert opens the cards, as Answer does.
- Cards are added only when the alarm rings again before the challenge is met: 5 per ring. A snooze or Stop
  followed by meeting the challenge before the next ring adds nothing.
- The challenge screen says how many cards the rings again added.
- Closing the cards after a snooze keeps the snooze; an answer ends it.
- A ring nobody answers falls silent when its 1-minute sound ends; it rings again 9 minutes later.
- Until the challenge is met, the system always holds the alarm's next ring and a backup ring every 10 minutes
  for an hour after it, even when the app is not running and the phone is locked. Stop, snooze, answers and
  closing the cards only move them later; only meeting the challenge clears them. Each ring is its own system
  alarm, so stopping one never removes another (owner, 2026-12-20, #177).
- On each scheduling the system holds only the alarms and rings the app knows; any other is cancelled. Only an
  occurrence whose rings were held counts as rung unseen (#182, #183).
- An alarm counts as ringing only while its ring sounds or waits for its challenge; a ring from an earlier
  challenge that was met never starts a new one.
- The diagnostics log dates every line and logs each ring set, moved and cleared.

**Open:** phone checks: the system Stop runs the intent without opening the app, the alert tap opens the cards, and the
app silencing the alarm itself does not (the diagnostics log has timed alarm lines for them).
The ring sound stops at 1 minute rather than looping; re-rings fire with the app killed and the phone locked;
cancel silences a ringing re-ring.

### Story 4: Never be stuck with a ringing phone (P2) · Met

- After 3 wrong answers in a row the cards get easier, one step at a time: choose-the-meaning only,
  then better-known words, then two meanings instead of four. A right answer keeps the current step.
- Targets:
  - Answering at random, the challenge is met within 30 answers in 95% of simulated runs.

### Story 5: An alarm can't be missed without warning (P1) · Not met

- When an alarm that is on can't ring (alarm permission is off, or the system holds no alarm for it), the Alarms tab
  shows a warning on it that says why and how to fix it, and a notification says the same as soon as the app finds it.
  The check runs at launch, when the Alarms tab opens and after every save.
- Each alarm also has a backup notification a minute after its ring time, removed once that ring has started, so it
  shows only when the alarm didn't sound.
- Each alarm has "Test ring": it rings 10 seconds later and stops once one card is answered right (owner,
  2026-11-28). It leaves the alarm as it was: a one-time alarm stays on, with its time and backup unchanged.
  The system Stop on a test ring ends the test: no snooze and no cards owed (owner, 2026-12-06). After the sheet
  closes the Alarms tab says "Test ring: this alarm rings in 10 seconds." until the ring starts or ends.
- The app asks for notification permission when the first alarm is saved; if it is refused, the warning says the
  backup and warning notifications are off, with an "Open Settings" button.
- Targets:
  - The check runs off the main actor and never delays the first render of the Alarms tab.
  - A missing registration is found at the next launch, tab open or save, and its notification is sent by that check.

## Edge Cases

- Putting the alarms back with the system (at launch and on opening the list) runs one at a time. A schedule the
  system refuses is tried once more at once, and if refused again the alarm is marked failed. The diagnostics log
  has the permission, each alarm's time, days and result, each alarm skipped as pending, and what the system holds
  after launch. An alarm the system already holds unchanged is left alone, not cancelled and set again.
- To Learn list empty or too small → the dictionary's most common words fill the challenge.
- Two alarms ring at once → one challenge stops both.
- The user has not allowed the app to set alarms → the alarm list says alarms cannot ring and offers
  the setting; nothing is scheduled.

## Assumptions

- Alarm settings and history stay on-device; the alarm sends nothing.
- The system's own alarm is unaffected.

## Platform Notes (iOS)

- A paired watch shows the ringing alarm with its buttons; the watch has no alarm API, so its Answer
  and Stop run on the phone and open the cards there (a phone check). Answering on the wrist is the watch alarm's (019, shelved).
- Alarms that sound through silent mode and focus use AlarmKit (iOS 26). Since iOS 26.1 its Stop
  button is drawn by the system and cannot be hidden or delayed, but the app's stop intent runs when
  it is pressed: that intent snoozes the alarm (9 minutes, 5 more cards) until the challenge is met. A
  secondary "Answer" button opens the app on the challenge. The ring is stood in for in simulator
  flows.
