# Contract: "Translate Screenshot" App Intent

The interface literacy exposes to Shortcuts (and therefore the Action button / Back Tap).

| Property | Value |
|---|---|
| Intent type | `TranslateScreenshotIntent: AppIntent` |
| Title | "Translate Screenshot" |
| Parameter | `screenshot: IntentFile`, required, content types: image (PNG, JPEG, HEIC) |
| Modes | `supportedModes = .foreground` (opens literacy) |
| Result | none (`.result()`); the app presents the translated view |
| Exposed via | `AppShortcutsProvider` phrase "Translate screen with literacy" |

## Behaviour

1. Decode `screenshot.data` into an in-memory image. Never write it to disk.
2. Hand it to `CaptureRouter.present(image:)` on the main actor, which replaces any capture
   currently shown.
3. Invalid or undecodable data → the app opens to an error state "Couldn't read that
   screenshot" with a Close button.

## The user's Shortcut ("Translate Screen")

1. *Take Screenshot*
2. *Translate Screenshot* (literacy) — Screenshot: output of step 1

Bound to: Settings → Action Button → Shortcut, or Settings → Accessibility → Touch → Back Tap.
