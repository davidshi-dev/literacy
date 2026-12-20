# Spec 019: Watch Alarm (Stop a Ringing Alarm on My Wrist)

**Status**: Shelved (owner, 2026-11-22) until watchOS offers AlarmKit · Not met (0 of 2 stories met)

watchOS has no AlarmKit and the phone can't wake the watch app, so the watch could ring only from its own
copy of the alarm times, scheduled while its app is open and at most 36 h ahead (`research.md`).
**Depends on**: alarm practice (012: the challenge, ringing and snoozes), app gate practice (016: the Yes/No card).

When an alarm rings, the watch on the user's wrist taps along with the phone and shows the alarm's cards,
so it can be stopped without reaching for the phone.

**Decisions** (owner, 2026-11-21):
- The watch is used only for a ringing alarm. It does no practice at other times: no taps during the day and
  no sessions on demand.
- A watch card is the gate's Yes/No card ("Does it mean …?").
- A right answer on the watch counts one toward the same challenge as the phone (5 right, plus 5 per ring again, 012).
  A wrong answer counts nothing.

## User Stories

### Story 1: Answer a ringing alarm's cards on my wrist (P1) · Not met

- When an alarm rings, the watch taps the wrist and shows the alarm's challenge: a word, one meaning, "Does it
  mean …?", Yes and No, and the right answers still needed.
- Half the cards show the word's own meaning and the rest show a wrong meaning, chosen the way the gate (016)
  chooses them.
- A right answer counts one and the next card comes. A wrong answer shows the right meaning, then the next card
  comes.
- Answers on the watch and on the phone count toward one challenge. Each answer counts as practice for its word.
- Targets:
  - The first card shows within 1 s of raising the wrist to a ringing alarm.
  - An answer on the watch reaches the phone's count within 1 s while the phone is in Bluetooth range.

### Story 2: The watch follows the alarm's ringing (P1) · Not met

- While the challenge is unmet, the watch taps whenever the phone rings: when the alarm first rings, and again
  each time it rings because a minute has passed without an answer.
- Meeting the challenge on either device stops the alarm on both devices and clears the watch's cards.
- A snooze from the watch follows 012: 9 minutes; 5 more cards only if the alarm rings again.
- Targets:
  - The phone and the watch stop within 2 s of the last right answer, on either device.
  - No path silences the alarm for more than 9 minutes without meeting the challenge (yes/no, as 012).

## Edge Cases

- Watch out of range of the phone, or not worn → only the phone rings. The challenge works on the phone as
  before.
- Watch goes out of range in the middle of the challenge → answers not yet delivered are sent when it is back in
  range. The phone's count is what stops the alarm.
- No due words → the filler cards 012 uses.

## Assumptions

- The watch is the user's own device. Words travel only between the user's phone and watch, and nothing else is
  sent.
- The alarm must still ring and stop on the phone alone. The watch is an extra way to answer, never a requirement.

## Platform Notes (iOS)

- A watchOS app target. The phone and the watch talk through Watch Connectivity. A paired watch already shows
  AlarmKit's ringing alarm with its buttons, and those buttons run on the phone (012). How the watch app learns
  that an alarm is ringing, taps and shows its cards is settled in research before tasks. If the phone can't tell
  the watch when an alarm rings, the watch keeps a copy of the alarm times and rings from it (owner, 2026-11-21).
