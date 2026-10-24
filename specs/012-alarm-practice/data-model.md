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
| `snoozes` | Snoozes used (each added a card). |
| `cardsAnswered`, `cardsRight` | Answers given during the challenge. |

## Challenge state (memory only, while ringing)

needed (5 + snoozes), right so far, wrong streak, difficulty step 0–3.
