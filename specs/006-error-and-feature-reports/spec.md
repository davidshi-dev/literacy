# Spec 006: Error and Feature Reports

**Status**: Draft. Filing, listing and the wired pull tool (US1, US2, FR-001–FR-004, FR-006,
FR-007) are built and their device check has passed. Attaching the translated view (FR-005), the
sent state (FR-006) and automatic delivery (US3, FR-008–FR-012, SC-003–SC-006) await owner approval
and the server spec.
**Depends on**: 007 (telemetry attached to a report), 001 FR-007 (screenshots stay on the phone).
**Amended by**: 008 FR-009–FR-013 (a third kind, "word", filed from the word sheet and To Learn).

The owner can file a bug report or a feature idea from any screen, with the context needed to act
on it already attached. Reports are held on the phone until they reach the owner: automatically
when the phone is online, staged on the phone until then. A wired pull tool is the interim route.

**Decisions** (owner, 2026-09-29): a report attaches both the translated and the untranslated view
of the capture; a network connection is the normal case when submitting, and being offline is a
temporary gap to ride out, not a mode to design for.

## User Stories

### US1 - Report a bug or idea from any screen (P2)

The owner taps Report, picks Bug or Feature, describes it (plus the expected result for a bug),
and saves. If a capture is showing, its translated and untranslated views go with the report.

1. **Given** a main screen, **When** Report is tapped, **Then** a form offers Bug/Feature,
   description and (for bugs) expected result.
2. **Given** a capture is showing, **Then** the form shows that the translated view and the
   original screenshot, as they were when Report was tapped, will be attached, warns that they may
   show private content, and lets the user remove them before saving.
3. **When** saved, **Then** the report keeps date, kind, text, screen name, app version, recent
   telemetry (US2) and the images.
4. **When** Reports is opened, **Then** reports can be read and deleted; a report not yet sent can
   be edited; each shows whether it is waiting or sent.

### US2 - Reports carry their technical context (P2)

Filing a report attaches recent telemetry automatically, so the owner needn't type timings.

1. **When** a report is filed, **Then** recent telemetry events and errors (007) are attached.
2. **When** the owner receives it, **Then** those entries are readable with the report.

### US3 - Reports reach the owner automatically (P2, planned)

Once saved, a report is sent to the owner's server without the owner doing anything. With no
connection it stays on the phone and goes when the connection returns.

1. **Given** the phone is online, **When** a report is saved, **Then** it is sent without user
   action.
2. **Given** no connection, **Then** it is held on the phone and sent automatically when the
   connection returns or the app next opens.
3. **Given** the server confirms receipt, **Then** the report's images and data are removed from
   the phone and the report shows as sent.
4. **Given** a send whose reply was lost, **Then** the retry does not create a duplicate.

## Edge Cases

- Empty description → Save disabled.
- No capture showing → the report has no images.
- A report is edited after it was sent → not allowed; file a new one.
- Server unreachable for a long time → reports stay until sent and are never dropped to make room.
- Telemetry store empty or unreadable → the report is filed without telemetry.

## Requirements

**Filing and listing**

- **FR-001**: A Report entry point on the translated view and the To Learn list.
- **FR-002**: Fields: kind (bug or feature), description (required), expected result (bugs).
- **FR-003**: Automatic context: date, screen name, app version/build.
- **FR-004**: Filing attaches recent telemetry (007), copied so the report stays meaningful after
  the telemetry is evicted.
- **FR-005**: When a capture is showing, the report carries both its translated view and its
  original screenshot as they were when Report was tapped, unless the user removes them.
- **FR-006**: An in-app list to read and delete reports, and edit those not yet sent, each marked
  waiting or sent.
- **FR-007**: Until automatic delivery exists, a tool copies all reports (with their images) off
  the phone over a wired connection without foregrounding the app, adds each to the backlog list
  without duplicates, and tells the phone which were copied so it deletes their images and marks
  them sent.

**Delivery (planned)**

- **FR-008**: A saved report is sent to the owner's server automatically when the phone is online,
  with no user action.
- **FR-009**: When offline, unsent reports stay on the phone, survive relaunch and force-quit, and
  are retried automatically when the connection returns and when the app opens.
- **FR-010**: Sending is idempotent: a report sent twice arrives once.
- **FR-011**: After confirmed receipt, a report's images and data are removed from the phone and
  the report is marked sent.
- **FR-012**: Unsent reports are never evicted to make room.
- **FR-013**: Reports are the only place a captured screenshot may leave the phone, and only when
  attached under FR-005.

### Key Entities

- **Report**: id, created date, kind, description, expected result?, screen, app version,
  telemetry snapshot, translated image?, original image?, delivery state (waiting / sent).
- **Telemetry snapshot**: recent telemetry entries (007) copied into the report at filing time.

## Success Criteria

- **SC-001**: Filing a report takes < 30 s.
- **SC-002**: A report filed after a failing capture includes that capture's telemetry with nothing
  typed.
- **SC-003**: Online, a report reaches the server within 1 minute of saving.
- **SC-004**: A report filed offline arrives within 1 minute of the connection returning, with 0
  lost in 20 trials that include a force-quit.
- **SC-005**: After delivery, 0 report images remain on the phone.
- **SC-006**: 0 duplicates on the server across 20 sends whose confirmation was dropped.

## Assumptions

- Sole owner/developer; no consent UI (single-owner device).
- The server, its API, its retention and its authentication are specified separately; that spec
  amends constitution principle I where needed. Until it exists, FR-007's wired pull is the only
  route.
- A connection is normally available when a report is filed; offline staging covers gaps.
- The report list is available in every build.

## Platform Notes (iOS)

- Pull tools: `tools/pull_feedback.sh` (with `tools/backlog.py`) over USB via `xcrun devicectl`.
  `backlog/inbox/` may hold private images and is gitignored; `docs/backlog.md` is committed.
- Reports are stored in `Documents/Feedback/` (JSON plus images).
- Automatic delivery will need a background-capable upload so reports send when the app isn't open;
  the choice belongs in the plan.
