# Feature Specification: In-app Feedback & Backlog

**Feature Branch**: `001-screenshot-translate` (built alongside; small developer-facing feature)

**Created**: 2026-09-28

**Status**: Approved in chat

**Input**: "A feature / testing method where I can input issues directly in the app, and next time
I implement features I can go through the feature list / bug list to know what to work on next."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Report a bug or idea from any screen (Priority: P1)

While using literacy the owner taps the ladybug button, picks Bug or Feature, types what happened
(and, for bugs, what they expected), optionally attaches the current screen, and saves.

**Independent Test**: File a bug with an attached screen and a feature without; both appear in
the Reports list with their context.

**Acceptance Scenarios**:

1. **Given** any main screen, **When** the owner taps Report, **Then** a form opens with Bug /
   Feature, description, expected result (bugs), and "Attach this screen" (off by default).
2. **Given** the form, **When** the owner saves, **Then** the report is stored with date, kind,
   text, screen name, app version, and the debug timing line if one is showing.
3. **Given** "Attach this screen" is on, **When** saved, **Then** an image of the screen as it
   looked when Report was tapped is stored with the report.
4. **Given** saved reports, **When** the owner opens More → Reports, **Then** they can read, edit
   and delete them.

### User Story 2 - Pull reports into the repo backlog (Priority: P2)

With the iPhone connected, the developer runs `tools/pull_feedback.sh`; reports are copied into
the repo and summarized in `docs/backlog.md`. Attached images are then deleted from the phone.

**Independent Test**: Run the script with two reports on the phone; both appear under
`backlog/inbox/`, `docs/backlog.md` lists them as `new`, and the phone no longer holds the images
after the app next opens.

**Acceptance Scenarios**:

1. **Given** reports on the phone, **When** the script runs, **Then** each report's JSON and image
   are copied to `backlog/inbox/` and a row is added to `docs/backlog.md` (id, kind, summary,
   status `new`).
2. **Given** a report already pulled, **When** the script runs again, **Then** no duplicate row is
   added.
3. **Given** pulled reports, **When** the app next opens, **Then** their attached images are
   deleted on the phone and the reports show as "Pulled".

### Edge Cases

- Empty description: Save disabled.
- Screen attachment on the translated view: it may contain private content; the toggle says so.
- Phone not connected: the script exits with a clear message.

## Requirements *(mandatory)*

- **FR-001**: Report entry point on the translated view and the To Learn list.
- **FR-002**: Report fields: kind (bug/feature), description (required), expected (bug only),
  optional screen attachment (default off).
- **FR-003**: Automatic context: created date, screen name, app version/build, debug timings.
- **FR-004**: Reports are files in the app's Documents/Feedback folder (JSON + optional PNG),
  never sent over the network.
- **FR-005**: In-app list to read, edit and delete reports; pulled reports are marked.
- **FR-006**: `tools/pull_feedback.sh` copies reports from a connected iPhone into
  `backlog/inbox/`, updates `docs/backlog.md` without duplicates, and writes a `pulled.json`
  manifest back to the phone.
- **FR-007**: On launch the app deletes images of reports listed in `pulled.json` and marks them
  pulled (constitution I, v1.1.0).

### Key Entities

- **Feedback Report**: id, createdAt, kind, description, expected?, screen, appVersion,
  timings?, hasAttachment, pulled.

## Success Criteria *(mandatory)*

- **SC-001**: Filing a report takes under 30 seconds.
- **SC-002**: One command brings all new reports into `docs/backlog.md`.
- **SC-003**: After a pull, no attached screen images remain on the phone.

## Assumptions

- Developer builds only need this; it may be hidden in release builds later.
- `backlog/inbox/` images may contain private content and are gitignored; `docs/backlog.md` is
  committed.
