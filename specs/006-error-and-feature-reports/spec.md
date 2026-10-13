# Spec 006: Error and Feature Reports

**Status**: Approved. Filing, listing and the wired pull (FR-001–FR-004, FR-007) are built and passed
the owner's phone check (R1, R2, R4; Sim versions not automated yet). FR-005 (both images and the text, always attached) and FR-014 are built; Sim checks R5–R7 are open. The sent state (FR-006) and automatic delivery (FR-008–FR-013) await the
server spec. FR-015 and SC-008 are planned (owner-approved, not built).
**Depends on**: 007-telemetry-logging (telemetry attached to a report).

The owner can file a bug report or a feature idea from any screen, with the context needed to act
on it already attached. Reports are held on the phone until they reach the owner: automatically
when the phone is online, staged on the phone until then. A wired pull tool is the interim route.
Word reports, filed from the word sheet and To Learn, are defined in 008-recognition-quality and
delivered like the others.

**Decisions** (owner): a report always carries the translated view, the untranslated view and the
text of the capture, and the form only tells the user what is attached; a network connection is the normal case when submitting, and being offline is a
temporary gap to ride out, not a mode to design for.

## User Stories

- **US1 (P2) Report a bug or idea from any screen**: FR-001–FR-003, FR-005, FR-006. The owner taps
  Report, picks Bug or Feature, describes it (plus the expected result for a bug), and saves; if a
  capture is showing, its views and its text go with the report.
- **US2 (P2) Reports carry their technical context**: FR-004. Recent telemetry is attached so the
  owner needn't type timings.
- **US3 (P2, planned) Reports reach the owner automatically**: FR-007–FR-013.
- **US4 (P2) Reporting never slows the screen**: FR-015.

## Edge Cases

- Empty description → Save disabled.
- No capture showing → the report has no images or text.
- Translation still running when Report is tapped → passages without a translation yet are
  included without one (FR-014).
- A report is edited after it was sent → not allowed; file a new one.
- Server unreachable for a long time → reports stay until sent and are never dropped to make room.
- Telemetry empty or unreadable → the report is filed without telemetry.

## Requirements

| ID | Requirement | Status |
|---|---|---|
| FR-001 | A Report entry point on the translated view and the To Learn list. | Built (R1) |
| FR-002 | Fields: kind (bug or feature), description (required), expected result (bugs). | Built (R2) |
| FR-003 | Automatic context: date, screen name, app version/build. | Built (R1) |
| FR-004 | Filing attaches recent telemetry, copied so the report stays meaningful after the telemetry is evicted. | Built (R1) |
| FR-005 | When a capture is showing, the report always carries the translated view, the original screenshot and the capture's text (FR-014) as they were when Report was tapped, and the form lists them and warns they may show private content. | Built (R5, R6, R7) |
| FR-006 | An in-app list to read and delete reports, and edit those not yet sent, each marked waiting or sent. | Built (R4); shows "pulled", not "sent" |
| FR-007 | Until automatic delivery exists, a tool copies all reports (with images) off the phone over a wired connection without foregrounding the app, adds each to the backlog list without duplicates, and tells the phone which were copied so it deletes their images and marks them sent. | Built (R2) |
| FR-008 | A saved report is sent to the owner's server automatically when the phone is online. | Not built |
| FR-009 | When offline, unsent reports stay on the phone, survive relaunch and force-quit, and are retried when the connection returns and when the app opens. | Not built |
| FR-010 | Sending is idempotent: a report sent twice arrives once. | Not built |
| FR-011 | After confirmed receipt, a report's images and data are removed from the phone and it is marked sent. | Not built |
| FR-012 | Unsent reports are never evicted to make room. | Not built |
| FR-013 | Reports are the only place a captured screenshot or recognized text may leave the phone, and only when attached under FR-005. | Built for the wired pull |
| FR-014 | The capture's text is every recognized passage's text and translation, marked kept or rejected, with each kept passage's word breakdown: every word with its reading aid and definition. | Built (R5) |
| FR-015 | Tapping Report, or a passage to open its word sheet, opens the form or sheet at once; the translated view and original are kept as they were at the tap and encoded for the report after it is open, off the UI thread, and recent telemetry is read the same way. | Planned (R8) |
| FR-016 | Removed (owner, 2026-10-01): no backup exclusion or age cap. Reports will be delivered as soon as the phone is online, so retention is handled by the server spec. | Removed |

### Key Entities

- **Report**: id, created date, kind, description, expected result?, screen, app version,
  telemetry snapshot, translated image?, original image?, captured passages? (FR-014), delivery
  state (waiting / sent).

## Success Criteria

| ID | Criterion | Status |
|---|---|---|
| SC-001 | Filing a report takes < 30 s. | Open (R3) |
| SC-002 | A report filed after a failing capture includes that capture's telemetry with nothing typed. | Built (R1) |
| SC-003 | Online, a report reaches the server within 1 minute of saving. | Not built |
| SC-004 | A report filed offline arrives within 1 minute of the connection returning, with 0 lost in 20 trials that include a force-quit. | Not built |
| SC-005 | After delivery, 0 report images remain on the phone. | Not built |
| SC-006 | 0 duplicates on the server across 20 sends whose confirmation was dropped. | Not built |
| SC-007 | A report filed with a capture showing carries the translated view, the original and the passages with nothing typed, and the form lists all three before saving (yes/no). | Built (R5) |
| SC-008 | On a 70-passage capture with 700 stored telemetry events, the Report form and a passage's word sheet open ≤ 100 ms after the tap. | Planned (R8), unmeasured |
| SC-009 | Removed with FR-016. | Removed |

## Assumptions

- Sole owner/developer; no consent UI.
- The server, its API, retention and authentication are specified separately, and that spec amends
  constitution principle I where needed. Until then the wired pull is the only route.
- The report list is available in every build.

## Platform Notes (iOS)

- Pull tools: `tools/pull_feedback.sh` (with `tools/backlog.py`) over USB via `xcrun devicectl`.
  `backlog/inbox/` may hold private images and is gitignored; `docs/backlog.md` is committed.
- Reports are stored in `Documents/Feedback/` (JSON plus images).
- Automatic delivery needs a background-capable upload so reports send when the app isn't open.
