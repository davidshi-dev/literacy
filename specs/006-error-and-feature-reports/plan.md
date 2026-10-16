# Plan: Error and Feature Reports

**Spec**: [spec.md](spec.md)

## Approach

Built: `FeedbackStore` (LiteracyKit `Feedback/`, one JSON file per report plus images under
`Documents/Feedback/`), `ReportButton` / `ReportsListView` (App `Feedback/`), and
`tools/pull_feedback.sh`. Filing copies `TelemetryStore.app.recent(10)` into
the report as a snapshot, so a report stays meaningful after the telemetry store evicts entries.

Capture content (Story 1): a report filed while a capture is showing always carries three
things, and the form only lists them. `CaptureSession.reportContent()` builds the passages (text,
translation, kept or rejected, and each kept passage's words with readings and definitions from the
session's tokens) and the original screenshot as PNG. The screen's window snapshot is the translated
view. `FeedbackStore.add` saves the original as `<id>.png` (unchanged, so the backtest and the pull
tool still find it) and the translated view as `<id>-translated.png`; the passages are a new
optional field of the report JSON, so old reports still decode. `ReportButton` takes the
`CaptureSession` instead of a flag and loses the attach toggle; the word sheet files its report with
the same content, taking the translated snapshot when the passage is tapped, before the sheet covers it.

### Delivery and issues (Stories 1 and 3)

Reports ride the queue, transport and server of `007-telemetry-logging` (its plan); this adds what is
specific to reports.

- **On the phone.** `DeliveryQueue.pending()` also lists reports not yet sent. Each is one upload: a
  multipart file in `Caches/Delivery/` with the report JSON and its two images (R1). On a 200,
  `FeedbackStore.markSent(_:)` deletes the images, passages and telemetry snapshot and sets `sent`,
  keeping the kind, description and date for the list. The wired pull's
  `applyPulledManifest` calls the same `markSent`, so there is one way to finish a report.
  `pulled` becomes `sent`; a stored `pulled: true` decodes as sent, so no migration step.
  Saving or editing a waiting report cancels any upload in flight for it and enqueues the new
  version. Unsent reports are never trimmed. A 400 or 413 marks the report failed with the server's reason
  and records a telemetry error; it waits for Retry or an edit. Deleting a report cancels its upload.
  With no server in the build nothing is sent.
- **Screens.** The Reports list marks each report Waiting, Sent or Failed; a failed one shows the
  server's reason and a Retry button (one tap), and editing it also resends. The form's note says
  the attachments stay on the phone until the report is sent. Nothing else changes.
- **On the server.** `POST /v1/reports` stores `reports/<id>/report.json` and the images in R2 and
  replies 200: that is the receipt. If the report is already stored it replies 200 and
  stores nothing. It then opens the issue in `ctx.waitUntil`, and a cron trigger every five
  minutes retries any report stored more than two minutes ago with no issue yet (R2). Before
  creating an issue the Worker lists issues labelled `from-app` since the report arrived and looks
  for the report id marker in their bodies, so a retry never opens a second one (R2). The issue
  number is then written to the report's R2 metadata.
- **The issue**: title `Bug: <first line>` / `Feature: …`, or for a word report `Word: <word>
  (<mistake>)`; labels `bug`/`feature`/`word` and `from-app` (the Worker creates a missing label
  once, ignoring "already exists"); body as in `data-model.md`. Images are shown inline
  through unguessable links served by the Worker from R2 (R3); nothing is committed to the
  repository. The passages go in a collapsed section; past GitHub's body limit they link to the full
  JSON the same way.
- **GitHub calls** (REST, `GITHUB_TOKEN`, `User-Agent: literacy-api`): `POST /repos/{repo}/issues`;
  `GET /repos/{repo}/issues?labels=from-app&state=all&since=<receivedAt>&per_page=100` for the marker
  check; `POST /repos/{repo}/labels` for a missing label. A 401 or 403 from GitHub (expired token)
  leaves the report waiting for the cron, which retries it; each cron run handles at most 3 reports,
  oldest first, so a long outage drains over a few runs; the run's caps keep it under the free plan's 50
  subrequests (R2 operations counted).
- **Images served** (`files.ts`): `image/png` or `application/json`, `Cache-Control: private,
  max-age=31536000, immutable`, `X-Robots-Tag: noindex`. A wrong id, token or name is the same 404.
- **Retention.** The cron lists closed issues (`GET /repos/{repo}/issues?labels=from-app&state=closed&since=<last run>`),
  records `closedAt` in the report's R2 metadata, and once it is more than 30 days old deletes the
  two images, sets `imagesRemoved` and comments once on the issue. The files route then answers 404.
  A word report (`kind` word) is skipped, because the backtest downloads its images from the owner
  route (`008-recognition-quality` Story 3).
  At most 20 reports are handled per run, like issue creation.
- **Daily limit.** `limits.ts` (`007-telemetry-logging` plan, R13) refuses a report past 20 per install
  per UTC day with 429 before storing anything; the phone holds reports until the next UTC day.
- **Limits.** A report body over 25 MB is 413 (two full-screen PNGs are a few MB), which the phone
  shows as failed.

- **Backtest** (`008-recognition-quality` Story 3): the Worker lists and serves word reports to
  the owner key only, and the backtest downloads missing ones into `backlog/inbox/` before it
  replays (R5).

## Constitution Check

| Principle | Status | Evidence |
|---|---|---|
| I. On-device & private (5.2.0) | ✅ | Voluntary submission. A report sends exactly: kind, description, expected result, screen, app version, telemetry snapshot, the translated view, the original screenshot, and the passages with translations and word breakdowns, plus the install id. It goes to the owner's Worker and R2, and becomes an issue in the owner's private repository with the images linked from R2. All but the kind, description and date are deleted from the phone once the server confirms receipt. |
| II. Apple frameworks first | ✅ | Foundation only; the server's dev tools are in 007-telemetry-logging's plan |
| III. Shared core | ✅ | `FeedbackStore` in LiteracyKit; screens are adapters |
| IV. Test-first core | ✅ `FeedbackStoreTests`, `DeliveryQueueTests`; server tests in Miniflare; Sim checks open | `quickstart.md` |
| V. One channel at a time | ✅ | Delivery only |
| VI. Fewest taps | ✅ | Save is the last tap; sending needs none |

## Layout

```
LiteracyKit Feedback/   FeedbackStore.markSent (shared by the pull and delivery), FeedbackReport.sent
LiteracyKit Delivery/   reports in DeliveryQueue.pending(); multipart body (007-telemetry-logging plan)
App Feedback/           ReportsListView: Waiting / Sent; ReportButton: the note's wording
server/src/reports.ts   POST /v1/reports, issue creation, cron retry
server/src/files.ts     GET /v1/files/<id>/<token>/<name>: images and passages for the issue
server/src/owner.ts     GET /v1/word-reports (owner key only)
Tests BacktestTests     downloads missing word reports before the run
server/test/            reports, idempotency, issue body, links
```
