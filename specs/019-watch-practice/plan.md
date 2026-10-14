# Plan 019: Watch Practice

## Approach

- `TapPlanner` in LiteracyKit (`Practice/`): from the settings (taps per day, hours) and the due list,
  makes the next 24 hours of taps (research R1); skips slots when nothing is due.
- `WatchAnswer` and word practice's `record(_:)`: answers carry their time, so answers from phone and
  watch are stored in time order.
- A watchOS app target: receives the plan, schedules notifications, shows the custom notification
  interface (R2) and a 5-card on-demand session; sends answers back.
- Phone: `WatchLink` (WatchConnectivity adapter) sends plans and receives answers; settings in
  practice preferences.

## Constitution Check

- I On-device: words travel only between the user's phone and watch. Pass.
- II Apple frameworks: watchOS SwiftUI, UserNotifications, WatchConnectivity. Pass.
- III Shared core: planning and recording in the kit; the watch app is an adapter. Pass.
- IV Test-first, no phone: `TapPlannerTests` (spread, hours, nothing due), answer-order tests; the
  watch's views run in the watch simulator with a fake link. The connectivity adapter is unchecked.
  Pass.
- V YAGNI: two meanings only; no complications. Pass.
- VI Fewest taps: one tap to answer. Pass.

## Layout

- `Packages/LiteracyKit/Sources/LiteracyKit/Practice/TapPlanner.swift`, `WatchAnswer.swift`.
- `Watch/` (new watchOS target in `project.yml`): `WatchApp`, `TapNotificationView`, `WatchSessionView`.
- `App/Watch/WatchLink.swift`.
