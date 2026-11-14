# Data Model 012: Alarm Practice

Kept in the shared defaults as JSON, not in the To Learn store; answers go to the store through word
practice.

## Alarm

| Field | Meaning |
|---|---|
| `id` | UUID, also the system alarm's id. |
| `time` | Hour and minute. |
| `repeatDays` | Weekdays; empty = once. |
| `label` | Shown on the list and the alert. |
| `isOn` | Scheduled or not. |

## Ring (history, last 100)

| Field | Meaning |
|---|---|
| `alarmID`, `rangAt`, `stoppedAt` | When it rang and when the challenge was met. |
| `snoozes` | Snoozes used (each added 5 cards). |
| `cardsAnswered`, `cardsRight` | Answers given during the challenge. |

## Challenge state (kept with the pending ring)

Survives the process: the alarms with a challenge pending (`alarm.pending`), the cards still needed (5 + snoozes,
less right answers; `alarm.cardsNeeded`) in the shared defaults, and the open Ring record (no `stoppedAt`) in the
history. A follow-up ring after the app was killed resumes the same challenge and the same record: one record per
ringing episode. An alarm that rings while others are still pending (after a kill) joins them: one challenge
and one saved count for all, and meeting it unlocks and ends every one. Cleared when the challenge is met.

Memory only: the wrong streak and difficulty step 0-3 (a resumed challenge starts at step 0).
