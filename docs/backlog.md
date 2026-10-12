# Backlog

Bugs and feature ideas filed from the app (More → Reports), pulled with `tools/pull_feedback.sh`.
Edit **Status** (new → planned → done) and **Spec** by hand when triaging.

| ID | Kind | Summary | Status | Spec | Filed |
|----|------|---------|--------|------|-------|
| `share-sheet` | 💡 feature | Capture from the Share Sheet (text / images from any app) | blocked | 022, 002 | 2026-09-28 |
| `safari-extension` | 💡 feature | Reading aid and word collection in Safari | blocked | 023 | 2026-10-12 |
| `08682b41` | 💡 feature | Take screenshot before back tap detected appears | new | | 2026-09-28 |
| `cad80bb9` | 🐞 bug | Some images are being picked up as text. Can the text filter be a bit stronger … | new | | 2026-09-28 |
| `return-to-source` | 💡 feature | Closing the translated screen returns to the app the screenshot was taken in | done | 009 | 2026-09-28 |
| `e034174b` | 🐞 bug | The 9:30 at the top right corner incorrectly detected a “Ri” | new | | 2026-09-28 |

## Details

### `08682b41` — Take screenshot before back tap detected appears

Take screenshot before back tap detected appears

- Screen: Translated screen
- Version: 0.1.0 (1)
- Filed: 2026-09-28T09:16:27Z
- Timings: `decode 1ms · to view 31ms · recognize @523ms · availability @523ms · firstTranslation @2.0s · translate @2.0s · 1 passages · total 2.0s`
- Screen image (local only, gitignored): `backlog/inbox/08682B41-6029-4D50-B9F8-AB909691E76F.png`

**Triage notes (2026-09-28):** the image shows iOS's "Back Tap — Double Tap Detected" banner in the
Dynamic Island captured in the screenshot, covering the top of the page (Taobao). Apps can't
suppress that banner. Options to evaluate: a short *Wait* before *Take Screenshot* in the
Shortcut (costs latency), ignoring/cropping the Dynamic Island region, or recommending the Action
button, which may not show the banner — measure first.

**Update (2026-09-28):** the owner no longer triggers capture with Back Tap — Action button only.
Re-check whether the Action button shows a banner before doing anything here.

### `share-sheet` — Capture from the Share Sheet

Share selected text or an image from any app (WeChat, Safari, Photos, Live Text) into the translate
→ collect flow. **Blocked on the paid Developer Program membership**: a native Share extension
needs the App Group to reach the To Learn store. Chosen design once unblocked: a native Share
extension with its UI in the sheet (watch the ~120 MB extension memory limit with CC-CEDICT and a
translation model loaded). Rejected: extension that opens the main app (unsupported hand-off);
interim Shortcut in the share sheet (owner chose to wait). Filed 2026-09-28.

### `safari-extension` — Reading aid and word collection in Safari

A Safari web extension that adds the reading aid over learning-language text on web pages, shows
meanings on tap and collects words (023-browsing-capture). **Blocked on the paid Developer Program
membership**, like `share-sheet`: the extension needs the App Group to reach the dictionary and the
To Learn store. Filed verbally 2026-10-12.

### `cad80bb9` — Some images are being picked up as text. Can the text filte…

Some images are being picked up as text. Can the text filter be a bit stronger / picky?

- Screen: Translated screen
- Version: 0.1.0 (1)
- Filed: 2026-09-28T12:01:56Z
- Telemetry at filing time:
  - `capture availability 554ms firstTranslation 773ms recognize 554ms translate 934ms · 23 passages · ready`
  - `capture availability 855ms recognize 855ms · 57 passages · ready`
- Screen image (local only, gitignored): `backlog/inbox/CAD80BB9-540F-486A-BCB1-1974EA46A9BE.png`

### `return-to-source` — Closing the translated screen returns to the source app

When I exit the translated screenshot, I want to land back where I took the screenshot (e.g.
Taobao), not on literacy's own page. Filed verbally 2026-09-28.

**Triage notes (2026-09-28):** `TranslateScreenshotIntent` runs with `supportedModes: .foreground`,
so iOS brings literacy to the front; closing only dismisses the overlay inside literacy. iOS has no
public API to switch back to the previous app (the private `suspend` selector only reaches the Home
screen, and would fail review). Options to evaluate: (1) run the intent without foregrounding and
show the translation as an App Intents interactive snippet over the source app — dismissing it
leaves the owner where they were, but the snippet is far smaller than the full-screen overlay and
has the extension-style memory limit (CC-CEDICT + translation model; see `share-sheet`); (2) keep the
full-screen overlay and rely on the system's top-left "◀" back breadcrumb — check on device what it
names after a Back Tap Shortcut (the source app, or Shortcuts); (3) a hybrid: snippet first, "Open
in literacy" for the full view and word sheet.

Capture is now triggered from the Action button only (Back Tap removed 2026-09-28), so check the
breadcrumb in option (2) after an Action-button run.

**Device check (2026-09-29):** after an Action-button capture, the translated screen
shows no "◀" back breadcrumb in the top-left, so option (2) is out. Next: options (1)/(3) — first a
spike to confirm the intent can recognize and translate without foregrounding, within the snippet
memory limit.

**Done (2026-09-29):** spec 009 capture card: a second Shortcut shows the result as a card over the
source app (paged, fills in as translations arrive, with Open for the overlay).

### `e034174b` — The 9:30 at the top right corner incorrectly detected a “Ri”

The 9:30 at the top right corner incorrectly detected a “Ri”

- Screen: Translated screen
- Version: 0.1.0 (1)
- Filed: 2026-09-28T23:31:04Z
- Telemetry at filing time:
  - `capture succeeded · recognize ok @487ms 59 · availability ok @487ms (installed) · crop ok @573ms 59/59 · collect ok @685ms 131 · translate ok @1.5s 59/59 · 59 passages · 131 words, 105 new`
  - `capture succeeded · recognize ok @622ms 11 · availability ok @622ms (downloadable) · crop ok @636ms 11/11 · collect ok @643ms 11 · translate ok @1.1s 11/11 · 11 passages · 11 words, 9 new`
  - `capture succeeded · recognize ok @480ms 17 · availability ok @480ms (installed) · crop ok @505ms 17/17 · collect ok @562ms 25 · translate ok @1.5s 17/17 · 17 passages · 25 words, 0 new`
- Screen image (local only, gitignored): `backlog/inbox/E034174B-37B4-4412-82D5-615A330C5600.png`
