# Research 012: Alarm Practice

## R1 Ringing through silent mode: AlarmKit

- **Decision**: schedule each alarm with the system alarm service for third-party apps (AlarmKit,
  iOS 26): fixed time or weekly repeat, the app's own ~1-minute alarm sound (`AlertSound.named`, owner 2026-12-12; was `.default`), an alert with "Stop" and a secondary
  "Answer" button whose custom behaviour opens literacy on the challenge.
- **Rationale**: it is the only supported way for a third-party alarm to sound through silent mode,
  focus modes and a restart without the app running.
- **Alternatives**: local notifications with a 30-second sound (silenced by silent mode and focus);
  keeping the app alive with audio in the background (killed by the system, rejected by review).

## R2 The challenge gates stopping: re-ring until met

- **Decision**: AlarmKit's system "Stop" cannot be held back: in the iOS 27 SDK `Alert.stopButton` is
  deprecated since 26.1 ("no longer used"), and the only hook is `AlarmConfiguration`'s `stopIntent`
  (a `LiveActivityIntent` run when Stop is pressed). So every ring also schedules a follow-up alarm one
  minute later (from the stop intent, and on ring as a backstop); only meeting the challenge cancels it. Pressing "Stop" without
  the challenge therefore silences the alarm for at most a minute. Snooze schedules the follow-up 9
  minutes out and adds 5 cards. The cards still needed and the open ring record are kept with the pending
  ring in the shared defaults, so a follow-up after the app was killed resumes the same challenge and record.
  Stop on a ring the app never heard of (it was killed) locks the alarm and opens its record before re-ringing;
  an alarm that is off or gone is not re-rung.
- **Rationale**: matches the spec ("no path stops the alarm without meeting the challenge") within
  what the platform allows; Alarmy's "wake-up check" works the same way.
- **To verify first** (a spike task): the custom "Answer" button opens the app on the challenge
  from the lock screen; a follow-up alarm scheduled in the alert's intent survives the original being
  stopped; a crash between the two cannot leave no alarm (schedule the follow-up before anything
  else, cancel it last).

## R3 Easier cards

- **Decision**: `AlarmChallenge` keeps a difficulty step 0–3. Three wrong answers in a row move one
  step: 1 = choose-meaning only, 2 = best-known words first, 3 = two meanings. A right answer resets
  the wrong-answer count but keeps the step. Each step is a new `SessionConfiguration` for the next
  cards (word practice, story 7).
- **Measurement to hold**: a unit test with a seeded random answerer runs 1,000 challenges; ≥ 95%
  finish within 30 answers. At step 3 a random answer is right half the time, so 5 right answers need
  about 10 more answers on average.
