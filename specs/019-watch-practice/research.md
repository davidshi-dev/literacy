# Research 019: Watch Alarm

Checked against the Xcode 27.2 SDKs (iPhoneOS27.2, WatchOS27.2) headers and swiftinterfaces, 2026-11-21.
"Header" means a file under `<sdk>/System/Library/Frameworks/<Framework>.framework`. Anything a header
cannot show is listed under "Only a watch can settle" and must not be called met without a device run.

## R1 Can the watch app learn that the phone's alarm rings?

- **Finding: not from the system.** `AlarmKit.framework` exists only in the iPhoneOS SDK (`AlarmKit.swiftinterface`:
  `@available(iOS 26.0, *)`); the WatchOS SDK has no AlarmKit and no ActivityKit. `WidgetKit`'s
  `ActivityConfiguration`, `ActivityFamily` and `supplementalActivityFamilies` are all
  `@available(watchOS, unavailable)` (iPhoneOS `WidgetKit.swiftinterface`), and the watchOS WidgetKit interface has no
  `ActivityConfiguration`. So the watch cannot observe `AlarmManager.alarms`/`alarmUpdates`, and a Live Activity cannot
  carry our own watch UI. The paired watch only mirrors the AlarmKit alert (the Stop/Answer buttons, run on the phone, 012).
- **The phone cannot be counted on to push the ring either.** The only ring signal on the phone is `alarmUpdates`
  (`SystemAlarmScheduler.started`), which runs while the app process runs. 012 R1 chose AlarmKit because the alarm rings
  "without the app running"; nothing in the headers says the app is launched when an alarm alerts. A first ring on a
  suspended or killed app is invisible to our code until Stop/Answer runs the intent (`AlarmIntents.swift`).
- **Watch Connectivity cannot wake the watch app** (`WCSession.h`, `sendMessage`: "If the counterpart app is not running
  the counterpart app will be launched upon receiving the message (iOS counterpart app only)"; `isReachable` needs the
  counterpart app running). `updateApplicationContext` and `transferUserInfo` are delivered "at an opportune time", wake
  the watch only through `WKWatchConnectivityRefreshBackgroundTask` (`WKBackgroundTask.h`), under a system budget, with no
  latency promise. `transferCurrentComplicationUserInfo` is `__WATCHOS_UNAVAILABLE` (phone side only, complications).
  None of them can meet "first card within 1 s of a wrist raise" for a ring the phone only learned of just now.
- **What runs in the watch background:** only a `WKExtendedRuntimeSession` that is running (R2), and refresh background
  tasks (WC, URL session, relevant shortcut, Bluetooth; `WKBackgroundTask.h`). A suspended watch app does nothing else.
- **Consequence:** the ring must be known on the watch ahead of time. That is the owner's Plan B, and it is the primary
  design, not the fallback (R4). A phone push when the phone happens to know (`sendMessage` while the watch app is
  reachable) is an optional extra and is not a requirement of any story.

## R2 Can the watch tap each time the phone re-rings?

- `WKExtendedRuntimeSession` (`WKExtendedRuntimeSession.h`): `notifyUser(hapticType:repeatHandler:)` plays a repeating
  haptic; "If the app is not active, this will result in a system alert UI"; the repeat interval must be > 0 and <= 60 s
  and the handler may change the haptic type; it plays until the wearer taps stop in the system alert, or the app
  invalidates the session while it is in an active UI state. It works only on a session scheduled with `startAtDate:`
  and in state running; otherwise it is ignored. `startAtDate:` is "for the alarm background mode" only.
- `WKInterfaceDevice` haptics need the app active (`WKInterfaceDevice.h`, UI actor), so they are not the background path.
- Taps follow the phone's 1-minute re-ring (012) with `repeatHandler` returning 60. The watch never sees the phone's
  re-ring; it repeats on its own clock from the planned ring time, so the two can differ by seconds. Acceptable: the story
  asks that the watch taps "whenever the phone rings", and both repeat each minute until the challenge is met.

## R3 Answer from the watch to the phone

- Watch to phone, `sendMessage(_:replyHandler:errorHandler:)`: launches the iOS app in the background when the phone
  app is not running (header text above). The watch app must be running to send (it is, in a session or in front).
  `isReachable` on watch needs the phone unlocked once after reboot (header: "needs to be unlocked"). The reply handler
  gives an ack. Fallback when unreachable: `transferUserInfo` (queued, survives exit, delivered on reconnect; matches the
  edge case "answers not yet delivered are sent when it is back in range").
- Phone stop: `AlarmManager.stop(id:)` is a plain synchronous `throws` call (`AlarmKit.swiftinterface`), not tied to a
  scene; `SystemAlarmScheduler.stopRinging` already uses it and `AlarmCoordinator.met()` calls it, then
  `cancelFollowUp`. Nothing in the header says it needs the app in front. Whether it silences an alerting alarm from a
  background wake is not documented: device check.
- App Intent alternative: our `LiveActivityIntent`s (`StopAlarmIntent`, `AnswerAlarmIntent`) are run by the system from
  the alert's buttons; there is no API to run one from another process or device. Not a path.
- Safety net that needs no stop: `met()` cancels the follow-up, so even if the live stop fails the alarm cannot come back,
  and the wearer ends the last ring with Stop on the phone. A met challenge then cannot re-ring.
- 1 s budget: the 1 s target is for an answer reaching the phone's count while in range; `sendMessage` gives that when
  the phone app is reachable or launches; background launch time is not specified (device check).

## R4 Plan B: the watch keeps the alarm times and rings itself

- The phone sends the alarms' next ring times (an alarm is time plus repeat days, `AlarmSettings`) and the card pack
  with `updateApplicationContext` (latest state only, so a stale plan is replaced, not queued). The watch plans only the
  next ring.
- Scheduling: `WKExtendedRuntimeSession.session()` then `startAtDate(_:)`. Limits from the header: at most 36 hours ahead
  (`WKExtendedRuntimeSessionErrorScheduledTooFarInAdvance`); the call must be made while the watch app is active
  (`...MustBeActiveToStartOrSchedule`), so a plan can be set only when the wearer opens the app, not from a background
  task; only one session per app may run (`...SessionInProgress`), so plan one scheduled session (the next ring), and
  after it ends the next is planned the next time the app is open. Needs the `alarm` value of `WKBackgroundModes`
  (`...NotApprovedToStartSession`: missing plist key or entitlement) and background app refresh on
  (`...BARDisabled`). `requestAutoLaunchAuthorizationStatus` (watchOS 9) is a one-time prompt, foreground only.
- How many scheduled sessions can wait at once, and how long a started alarm session may run, are not in the header.
- **Weakness:** a repeating alarm needs the wearer to open the watch app within 36 hours of each ring, or the next
  ring is not on the watch (the phone still rings). A phone that rings and the wrist that does not is the safe
  failure (spec: the watch is an extra). The watch shows when its next ring is planned.
- **Stopping together:**
  - Phone stops when the challenge is met on the phone: phone `sendMessage("met")` (else `transferUserInfo`); the watch
    ends its session. The header allows `invalidate()` for an alarm alert only while the app is active, so a watch in the
    background keeps tapping until the wearer taps stop on the system alert. Cannot be avoided with these APIs: show
    this in the spec as a known limit.
  - Watch answers right and meets the challenge: the answer reaches the phone (R3), `met()` stops the alarm there, the
    watch ends its own session (it is active, the card is on screen).
  - Both stops must also not strand a ring: the phone's `met()` cancels the follow-up last (012 R2).

## R5 What the existing code needs

Phone, today:
- Scheduling and stopping, `App/Alarm/SystemAlarmScheduler.swift`: `schedule`, `cancel`, `scheduleFollowUp`,
  `cancelFollowUp`, `stopRinging` (stops `alarmID` and the follow-up id while `.alerting`), `started` (alarmUpdates).
  The kit port is `Alarm/AlarmScheduling.swift`; the logic is `Alarm/AlarmCoordinator.swift` (`scheduleAll`, `followUp`,
  `stopped`, `snooze`, `answered(correct:)`, `met()`, `leave`). Intents in `App/Alarm/AlarmIntents.swift`; wiring in
  `App/Alarm/AlarmServices.swift` (`ring`, `answer`, `stopped`, `close`). The challenge is `Alarm/AlarmChallenge.swift`
  (`onAnswer`, `choose`, `snooze`, `isMet`, 5 cards + 5 per snooze).
- Cards: the watch card is `GateCard` (`Gate/Gate.swift`: word, reading, shown, rightMeaning; already `Codable`,
  `Sendable`), chosen by the gate's rule (016).
- New in the kit (tested without a device): a small watch-message type (ring plan, card pack, answer, met, snooze) and
  the handling of a remote answer in the coordinator (one counter, `answered(correct:)`), plus a `AlarmScheduling`-like
  hook so `met()` tells the watch. `LiteracyKit` is `platforms: [.iOS(.v26), .macOS(.v26)]` and bundles the dictionary:
  the watch must link a slim product (the message types and `GateCard`), as `RimeEngine` and the dictionary do; add
  `.watchOS(...)` to that product only.

`project.yml` for a watch app (tried with XcodeGen 2.46 in a scratch project: it generated an "Embed Watch Content" copy
phase into `$(CONTENTS_FOLDER_PATH)/Watch` from this alone):
- A new target `LiteracyWatch`: `type: application`, `platform: watchOS`, `deploymentTarget: watchOS: "26.0"` (the iOS
  target is 26.1; pick the matching watchOS release), `sources: [Watch]`, `dependencies: [package: LiteracyKit (slim product)]`.
- Settings: `PRODUCT_BUNDLE_IDENTIFIER: com.davidshi.literacy.watchkitapp` (must start with the phone's id);
  `INFOPLIST_KEY_WKCompanionAppBundleIdentifier: com.davidshi.literacy`; `INFOPLIST_KEY_WKApplication: YES` (or an
  Info.plist `WKApplication: true`); `WKBackgroundModes: [alarm]` needs an Info.plist (`info:` block), not an
  INFOPLIST_KEY; `TARGETED_DEVICE_FAMILY: "4"`; same `DEVELOPMENT_TEAM`.
- `Literacy` gets `- target: LiteracyWatch` under `dependencies` (embeds it). Both apps join the app group only if they
  share files; a phone and watch do not share a container, so Watch Connectivity is the only channel (spec: "nothing
  else is sent").
- `tools/test.sh` and the CI destinations build only iOS today: a watch build and the simulator watch pair are a new
  setup; this research ran none (no simulator allowed).

## Only a watch can settle (device or paired simulator; not met by headers)

1. The alarm session's system alert: does tapping or raising the wrist open our app on the card within 1 s?
2. How long an alarm session runs and whether two sessions can be scheduled at once.
3. `sendMessage` from the watch to a locked, suspended phone: time to launch, and `AlarmManager.stop` from that wake.
4. Whether a watch in the background can silence its tapping from a `met` message.

## Recommended design (10 lines)

1. Plan B is the design: the phone cannot tell the watch about a ring it may never hear (R1).
2. The phone stays the only authority for the challenge, counts, snoozes and stopping (012 unchanged).
3. The phone sends the next ring time and a card pack of `GateCard`s with `updateApplicationContext`.
4. The watch schedules one alarm-type `WKExtendedRuntimeSession` at the next ring (at most 36 h ahead, set while open).
5. At the ring, `notifyUser(hapticType:)` taps every 60 s; the system alert opens the app on the first card.
6. Cards come from the local pack, so the first card needs no phone round trip.
7. Each answer goes with `sendMessage` (ack) and `transferUserInfo` as the fallback; the phone counts it once.
8. The phone's `met()` stops the alarm and cancels the follow-up, then tells the watch to end its session.
9. A snooze on the watch counts as 012 (9 minutes, 5 more cards) through the same message.
10. Known limits to state in the spec: the next ring is on the watch only if it was opened within 36 h; a background watch
    taps until its stop is tapped.

Units: 3.
1. Kit: watch message types, remote answer and `met` in the coordinator, slim package product, tests (no watch needed).
2. Watch app: target in `project.yml`, WCSession on both sides, card pack and plan sync, the Yes/No card view, answers.
3. Watch ring: the alarm session (plan, taps, stop together) and the device checks above, with the spec's limits.
