# Spec 019: Watch Practice (Words on the Wrist)

**Status**: Draft idea, not clarified · Not met (0 of 4 stories met)
**Depends on**: word practice (due words and checked cards).

A few times a day the watch taps the user's wrist with one due word and two meanings to choose from.
A few seconds per card, spread through the day, with no phone needed.

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed; what is not yet true or checked is
under **Open**.

## User Stories

### Story 1: Answer a card on my wrist (P1) · Not met

- A watch notification shows one due word with its reading aid and two meanings.
- Tapping a meaning says at once whether it was right and shows the right one; the answer counts as
  a checked practice answer.
- An unanswered card expires at the next tap without being graded.
- Targets:
  - Answering takes 1 tap on the watch.
  - Watch answers reach the phone's list within 1 minute of the watch being near the phone.

### Story 2: Choose when the watch asks (P2) · Not met

- The user picks taps per day (0–8, default 3) and the hours they may come (default 9:00–21:00);
  taps are spread with some randomness.
- Taps respect the watch's focus modes.

### Story 3: Practise on the watch on demand (P3) · Not met

- The watch app runs a 5-card session on demand.

### Story 4: Stop a ringing alarm on my wrist (P3) · Not met

- A ringing alarm's Answer on the watch opens its challenge on the watch; the answers count toward
  the same challenge as on the phone, and meeting it there stops the alarm everywhere.

## Edge Cases

- Watch away from the phone → cards already sent can be answered; answers sync later.
- Same word answered on phone and watch → both answers are recorded in time order.
- Nothing due → no tap in that slot.

## Assumptions

- The watch is the user's own device; words sync between phone and watch only; nothing else is sent.

## Platform Notes (iOS)

- A watchOS app with notification actions; words sync from the phone (Watch Connectivity).
