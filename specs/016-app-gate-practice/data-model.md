# Data model 016: App Gate Practice

All in the App Group defaults (`AppGroup.defaults`), JSON, read by the app and by the shield and monitor extensions.
Nothing leaves the phone.

| Key | Type | Written by | Notes |
|---|---|---|---|
| `gate.allowedMinutes` | Int | setup | 5, 15 or 30; anything else reads as 15 |
| `gate.lockoutMinutes` | Int | setup | 0 (Off), 5, 15 or 30; anything else reads as 15 |
| `gate.apps` | `[appKey: GateAppState]` | action extension | `day`, `passes`, `right` (toward this open), `allowedUntil`, `missed`, `wrongRun` (wrong answers in a row), `lockedUntil`; a different `day` reads as `passes 0, right 0`, keeping `allowedUntil` |
| `gate.cards` | `[GateCard]` | app | the deck; first is on the shield. `GateCard`: word, reading, the meaning shown, the right meaning, To Learn entry id (nil for a set or common word) |
| `gate.asked` | `[GateCard]` | action extension | cards already asked; they come again, reshuffled, when `gate.cards` runs out |
| `gate.pending` | `[PendingGateAnswer]` | action extension | answers for To Learn words waiting to be recorded as practice; capped at 500 |
| `gate.days` | `[yyyy-MM-dd: GateTally]` | action extension | gates passed and cards answered; 14 days kept |

`appKey` is a string derived by the app from an encoded `ApplicationToken`; the kit treats it as opaque.
Needed count for an app today = `5 + 5 * passes`; remaining = needed - `right`.
The month's set is read from `wordofthehour.json` (017) when the app prepares the deck, not by the extensions.
