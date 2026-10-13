# Spec 019: Watch Practice (Words on the Wrist)

**Status**: Draft idea, not clarified or approved. **Depends on**: word practice (due words and
checked cards).

A few times a day the watch taps the user's wrist with one due word and two meanings to choose
from. A few seconds per card, spread through the day, with no phone needed.

## User Stories

- **US1 (P1) Answer a card on my wrist**: FR-001–FR-004.
- **US2 (P2) Choose when the watch asks**: FR-005, FR-006.
- **US3 (P3) Practise on the watch on demand**: FR-007.

## Edge Cases

- Watch away from the phone → cards already sent can be answered; answers sync later.
- Same word answered on phone and watch → both answers are recorded in time order.
- Nothing due → no tap in that slot.

## Requirements

| ID | Requirement |
|---|---|
| FR-001 | A watch notification shows one due word with its reading aid and two meanings. |
| FR-002 | Tapping a meaning says at once whether it was right and shows the right one. |
| FR-003 | Answers count as checked practice answers. |
| FR-004 | An unanswered card expires at the next tap without being graded. |
| FR-005 | The user picks taps per day (0–8, default 3) and the hours they may come (default 9:00–21:00); taps are spread with some randomness. |
| FR-006 | Taps respect the watch's focus modes. |
| FR-007 | The watch app runs a 5-card session on demand. |

## Success Criteria

| ID | Criterion |
|---|---|
| SC-001 | Answering a tap takes 1 tap on the watch. |
| SC-002 | Watch answers reach the phone's list within 1 minute of the watch being near the phone. |

## Assumptions

- The watch is the user's own device; words sync between phone and watch only; nothing else is sent.

## Platform Notes (iOS)

- A watchOS app with notification actions; words sync from the phone (Watch Connectivity).
