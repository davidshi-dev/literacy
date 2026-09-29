# Feature Specification: In-app Feedback & Backlog

**Feature Branch**: `001-screenshot-translate` (built alongside) · **Created**: 2026-09-28

**Status**: Implemented. The timings line is replaced by telemetry (007 FR-008).

**Input**: "A feature / testing method where I can input issues directly in the app, and next time
I implement features I can go through the feature list / bug list to know what to work on next."

## User Scenarios & Testing

### US1 - Report a bug or idea from any screen (P1)

The owner taps Report, picks Bug or Feature, describes it (plus expected result for bugs),
optionally attaches the current screen, and saves.

**Independent Test**: File a bug with a screen and a feature without; both appear in Reports.

1. **Given** a main screen, **When** Report is tapped, **Then** a form offers Bug/Feature,
   description, expected (bugs), and "Attach this screen" (off by default).
2. **When** saved, **Then** the report keeps date, kind, text, screen name, app version and
   diagnostics.
3. **Given** "Attach this screen" is on, **Then** the screen as it was when Report was tapped is
   stored.
4. **Given** reports, **When** Reports is opened, **Then** they can be read, edited and deleted.

### US2 - Pull reports into the repo backlog (P2)

With the phone connected, the developer runs the pull tool; reports land in the repo and
`docs/backlog.md`, and attached images are then deleted from the phone.

**Independent Test**: Pull two reports; both are in `backlog/inbox/` and listed `new`; the phone
no longer holds their images after the app next opens.

1. **When** the tool runs, **Then** each report (data + image) is copied to `backlog/inbox/` and
   gets a `docs/backlog.md` row (id, kind, summary, status `new`).
2. **Given** a report already pulled, **Then** no duplicate row is added.
3. **When** the app next opens, **Then** pulled reports' images are deleted and they show "Pulled".

### Edge Cases

- Empty description → Save disabled.
- Attaching the translated view → the toggle warns it may show private content.
- Phone not connected → the tool exits with a clear message.

## Requirements

- **FR-001**: Report entry point on the translated view and the To Learn list.
- **FR-002**: Fields: kind, description (required), expected (bugs), screen attachment (off by
  default).
- **FR-003**: Automatic context: date, screen name, app version/build, diagnostics.
- **FR-004**: Reports are files in app-private storage (data + optional image); never sent over
  the network.
- **FR-005**: In-app list to read, edit and delete; pulled reports are marked.
- **FR-006**: A pull tool copies reports from the connected phone into `backlog/inbox/`, updates
  `docs/backlog.md` without duplicates, and writes a `pulled.json` manifest to the phone.
- **FR-007**: On launch, the app deletes images of reports in `pulled.json` and marks them pulled
  (constitution I).

**Feedback Report**: id, createdAt, kind, description, expected?, screen, appVersion, diagnostics?,
hasAttachment, pulled.

## Success Criteria

- **SC-001**: Filing a report takes < 30 s.
- **SC-002**: One command brings all new reports into `docs/backlog.md`.
- **SC-003**: After a pull, no attached images remain on the phone.

## Assumptions

- Developer builds need this; it may be hidden in release builds.
- `backlog/inbox/` may hold private images and is gitignored; `docs/backlog.md` is committed.

## Platform Notes (iOS)

- Storage: `Documents/Feedback/` (JSON + PNG). Pull tool: `tools/pull_feedback.sh` over USB via
  `xcrun devicectl`.
