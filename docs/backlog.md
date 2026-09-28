# Backlog

Bugs and feature ideas filed from the app (More → Reports), pulled with `tools/pull_feedback.sh`.
Edit **Status** (new → planned → done) and **Spec** by hand when triaging.

| ID | Kind | Summary | Status | Spec | Filed |
|----|------|---------|--------|------|-------|
| `08682b41` | 💡 feature | Take screenshot before back tap detected appears | new | | 2026-09-28 |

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
