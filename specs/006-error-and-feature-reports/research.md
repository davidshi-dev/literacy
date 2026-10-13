# Research

## R1. One multipart upload per report

The report JSON and its two images go in one `multipart/form-data` body written to a file, because
the background session uploads only from files (007-telemetry-logging R7). One request means the
server receives a report whole or not at all, so "stored" and "confirmed" are the same moment.
Workers accept bodies up to 100 MB; a report with two full screenshots is a few MB.

## R2. Issue creation after receipt, retried, never doubled

The phone's confirmation cannot wait on GitHub, so the Worker replies once R2 holds the report and
opens the issue afterwards in `ctx.waitUntil`. A cron trigger every five minutes picks up any report
stored more than two minutes ago without an issue number (GitHub down, a token expired), which
bounds the five minutes the spec allows. To avoid a second issue when the first call succeeded but its number
was never saved, the Worker first lists issues labelled `from-app` updated since the report arrived
and looks for the hidden marker `<!-- report:<id> -->` in their bodies. Listing is used instead of
search because the search index lags. A Durable Object lock was rejected: one owner's report rate
makes concurrent attempts on one report practically impossible, and the marker check catches the
result anyway.

## R3. Images inline through unguessable links

GitHub has no public API for issue attachments. The Worker keeps the images in R2 and serves them
at `/v1/files/<report id>/<token>/<name>`, where the token is 128 random bits stored with the report;
the issue embeds those URLs, so the images show inline and nothing is committed to the repository.
GitHub fetches the image through its own proxy, so the link is not exposed to whoever
views the issue, but anyone given the URL can open it. Rejected: committing images to a branch
(owner declined), GitHub's internal upload endpoint (undocumented, needs a browser session).
Owner-confirmed. Switching later changes only `server/src/files.ts` and the issue body.

## R4. Sent replaces pulled

`pulled` and `sent` mean the same thing: the owner has the report and the phone has dropped its
contents. One `markSent` serves the wired pull and delivery; an old `pulled: true` decodes as sent.
Keeping the kind, description and date lets the list still show what was filed.

## R5. Backtest cases from the server

Recognition quality's backtest (`008-recognition-quality`, Story 3): `GET /v1/word-reports?since=<date>` lists word reports
received after a date, and `GET /v1/word-reports/<id>` returns one as the same multipart body the
phone sent. Both need `Authorization: Bearer <owner key>`, a separate Worker secret `OWNER_KEY` that
no build carries; an install key gets 401. The backtest test downloads the missing ones into
`backlog/inbox/` (`<id>.json` and `<id>.png`, the layout it reads today) before replaying, reading
the key and URL from `LITERACY_OWNER_KEY` and `LITERACY_API_URL` in the environment; without them,
or offline, it replays what is there and prints why.
