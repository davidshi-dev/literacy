# Spec 006: Error and Feature Reports

**Status**: Approved. Filing, listing and the wired pull (FR-001–FR-004, FR-007) are built and passed
the owner's phone check (R1, R2, R4; Sim versions not automated yet). FR-005 (both images and the text, always attached) and FR-014 are built; Sim checks R5–R7 are open. FR-015 and SC-008 are planned (owner-approved, not built). Delivery to the server and the
repository (FR-008–FR-012, FR-017, FR-018, SC-003–SC-006, SC-010) and the sent state (FR-006) are
approved, not built.
**Depends on**: 007-telemetry-logging (telemetry attached to a report; the server and how sending
works).

The owner can file a bug report or a feature idea from any screen, with the context needed to act
on it already attached. A saved report is sent on its own and becomes an issue in the project's private
repository, so the owner triages it there with no cable or script. Reports are held on the phone
until the server confirms receipt. A wired pull tool is the interim route.
Word reports, filed from the word sheet and To Learn, are defined in 008-recognition-quality and
delivered like the others.

**Decisions** (owner): a report always carries the translated view, the untranslated view and the
text of the capture, and the form only tells the user what is attached; a network connection is the normal case when submitting, and being offline is a
temporary gap to ride out, not a mode to design for; each report becomes one issue in the
project's private repository, created by the owner's server so the app never holds a repository
credential, with its images attached to the issue and never committed to the repository; what
the user voluntarily submits is exempt from keeping captured content on-device.

## User Stories

- **US1 (P2) Report a bug or idea from any screen**: FR-001–FR-003, FR-005, FR-006. The owner taps
  Report, picks Bug or Feature, describes it (plus the expected result for a bug), and saves; if a
  capture is showing, its views and its text go with the report.
- **US2 (P2) Reports carry their technical context**: FR-004. Recent telemetry is attached so the
  owner needn't type timings.
- **US3 (P1) A filed report appears as an issue**: FR-008–FR-012, FR-017, FR-018. The owner
  saves, and later finds the issue with its images, telemetry and capture text in the repository.
- **US4 (P2) Reporting never slows the screen**: FR-015.

## Edge Cases

- Empty description → Save disabled.
- No capture showing → the report has no images or text.
- Translation still running when Report is tapped → passages without a translation yet are
  included without one (FR-014).
- A report is edited after it was sent → not allowed; file a new one.
- Telemetry empty or unreadable → the report is filed without telemetry.
- A report is deleted in the app before it is sent → it is never sent; after → the issue stays.
- A report is too large for the server → it stays on the phone, marked waiting, and the failure is
  a telemetry error entry.
- The repository host is down → the server keeps the report and creates the issue later (FR-018).

## Requirements

| ID | Requirement | Status |
|---|---|---|
| FR-001 | A Report entry point on the translated view and the To Learn list. | Built (R1) |
| FR-002 | Fields: kind (bug or feature), description (required), expected result (bugs). | Built (R2) |
| FR-003 | Automatic context: date, screen name, app version/build. | Built (R1) |
| FR-004 | Filing attaches recent telemetry, copied so the report stays meaningful after the telemetry is evicted. | Built (R1) |
| FR-005 | When a capture is showing, the report always carries the translated view, the original screenshot and the capture's text (FR-014) as they were when Report was tapped, and the form lists them and warns they may show private content. | Built (R5, R6, R7) |
| FR-006 | An in-app list to read and delete reports, and edit those not yet sent, each marked waiting or sent. | Built (R4); shows "pulled", not "sent" |
| FR-007 | Until automatic delivery exists, a tool copies all reports (with images) off the phone over a wired connection without foregrounding the app, and tells the phone which were copied so it deletes their images and marks them sent. | Built (R2) |
| FR-008 | A saved report is sent to the owner's server automatically when the phone is online, with no user action; retries and duplicates are handled as 007-telemetry-logging FR-021 and FR-022 specify. | Approved, not built |
| FR-009 | Each report becomes exactly one issue in the project's private repository, titled from its kind and the first line of its description and labelled with its kind (bug, feature or word) and as filed from the app. | Approved, not built |
| FR-010 | The issue body holds the description, expected result, screen, app version and build, the telemetry snapshot, and the capture's passages (FR-014). | Approved, not built |
| FR-011 | After confirmed receipt, a report's images and data are removed from the phone and it is marked sent. | Approved, not built |
| FR-012 | Unsent reports are never evicted to make room. | Approved, not built |
| FR-013 | Reports are the only place a captured screenshot or recognized text may leave the phone, only when attached under FR-005, and only to the owner's server and the issue it creates. | Built for the wired pull |
| FR-014 | The capture's text is every recognized passage's text and translation, marked kept or rejected, with each kept passage's word breakdown: every word with its reading aid and definition. | Built (R5) |
| FR-015 | Tapping Report, or a passage to open its word sheet, opens the form or sheet at once; the translated view and original are kept as they were at the tap and encoded for the report after it is open, off the UI thread, and recent telemetry is read the same way. | Planned (R8) |
| FR-016 | Removed (owner, 2026-10-01): no backup exclusion or age cap. Reports will be delivered as soon as the phone is online, so retention is handled by FR-011. | Removed |
| FR-017 | The translated view and the original screenshot are attached to the issue and shown inline in it; neither is committed to the repository. | Approved, not built |
| FR-018 | The server confirms a report once it holds it durably, then creates its issue within 5 minutes, retrying until it succeeds; retries never create a second issue. | Approved, not built |

### Key Entities

- **Report**: id, created date, kind, description, expected result?, screen, app version,
  telemetry snapshot, translated image?, original image?, captured passages? (FR-014), delivery
  state (waiting / sent).

## Success Criteria

| ID | Criterion | Status |
|---|---|---|
| SC-001 | Filing a report takes < 30 s. | Open (R3) |
| SC-002 | A report filed after a failing capture includes that capture's telemetry with nothing typed. | Built (R1) |
| SC-003 | Online, 95% of reports appear as issues within 1 minute of saving, over 20 trials. | Approved, not built |
| SC-004 | A report filed offline appears as an issue within 1 minute of the connection returning, with 0 lost in 20 trials that include a force-quit. | Approved, not built |
| SC-005 | After a report is sent, 0 of its images remain on the phone. | Approved, not built |
| SC-006 | 0 duplicate issues across 20 sends whose confirmation was dropped. | Approved, not built |
| SC-007 | A report filed with a capture showing carries the translated view, the original and the passages with nothing typed, and the form lists all three before saving (yes/no). | Built (R5) |
| SC-008 | On a 70-passage capture with 700 stored telemetry events, the Report form and a passage's word sheet open ≤ 100 ms after the tap. | Planned (R8), unmeasured |
| SC-009 | Removed with FR-016. | Removed |
| SC-010 | The owner can triage a report from its issue alone, with no cable and no script (yes/no). | Approved, not built |

## Assumptions

- Sole owner/developer; no consent UI.
- Until FR-008 is built, the wired pull is the only route; the pull tools are removed once it is.
- The repository is private, and its issue list is where reports are triaged.
- Report images are kept as long as their issue; no report data is deleted automatically.
- The report list is available in every build.

## Platform Notes (iOS)

- Pull tool: `tools/pull_feedback.sh` over USB via `xcrun devicectl`. `backlog/inbox/` may hold
  private images and is gitignored.
- Reports are stored in `Documents/Feedback/` (JSON plus images).
- The server is the Cloudflare Worker of 007-telemetry-logging; it holds the GitHub credential as a
  secret. GitHub has no public API for issue attachments, so how images are attached (FR-017) is a
  plan decision.
