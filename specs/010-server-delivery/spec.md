# Spec 010: Server Delivery

**Status**: Draft. Awaiting owner approval.
**Depends on**: 006-error-and-feature-reports (what a report holds), 007-telemetry-logging (what
telemetry holds).

Reports and telemetry reach the owner on their own, without a cable or a script. A saved bug,
feature or word report becomes an issue in the project's private repository; recorded telemetry is
stored on the owner's server where the owner can query it. Both are held on the phone only until
the server confirms receipt.

**Decisions** (owner): the owner's server receives everything the phone sends, and is the only
holder of the repository credential, so the app never has one. Each report becomes one repository
issue with its images attached. Telemetry goes to the same server. The phone identifies itself with
a per-install key, not an account. A network connection is the normal case; being offline is a
temporary gap to ride out, not a mode to design for.

## User Stories

- **US1 (P1) A filed report appears as an issue**: FR-001, FR-004, FR-009–FR-014. The owner taps
  Save and later finds the issue, with its images, telemetry and capture text, in the repository.
- **US2 (P1) Telemetry arrives without pulling**: FR-002, FR-015–FR-017. The owner reads captures
  and errors from a computer, with the phone untouched.
- **US3 (P2) Nothing is lost or doubled on a bad connection**: FR-003–FR-006.
- **US4 (P2) Only this app can send**: FR-007, FR-008.

## Edge Cases

- A report is deleted in the app before it is sent → it is never sent.
- A report is deleted in the app after it is sent → the issue stays.
- A report is too large for the server to accept → it stays on the phone, marked waiting, and the
  failure is a telemetry error entry.
- The repository host is down → the server keeps the report and creates the issue when it can
  (FR-013); the phone is not held up.
- The phone's clock is wrong → ordering and eviction use the server's receipt time.
- The install key is replaced in a new build → older builds are rejected until updated.

## Requirements

### Delivery (reports and telemetry)

| ID | Requirement | Status |
|---|---|---|
| FR-001 | A saved report is sent to the server automatically when the phone is online, with no user action. | Not built |
| FR-002 | Recorded telemetry is sent to the server automatically when the phone is online, in batches. | Not built |
| FR-003 | When offline, unsent reports and telemetry stay on the phone, survive relaunch and force-quit, and are retried when the connection returns and when the app opens. | Not built |
| FR-004 | Sending is idempotent: every report and telemetry entry has a stable id, and one sent twice arrives once. | Not built |
| FR-005 | Unsent reports are never evicted to make room. Unsent telemetry is evicted only by the cap in 007-telemetry-logging FR-007. | Not built |
| FR-006 | Delivery never blocks, delays or fails filing a report or a capture; its failures are retried silently and recorded as telemetry errors. | Not built |
| FR-007 | The server accepts a request only if it carries a valid install key; any other request is rejected and nothing is stored. | Not built |
| FR-008 | Each install has a random id created on first launch and sent with everything. No account, name or device identifier is sent. | Not built |

### Reports become issues

| ID | Requirement | Status |
|---|---|---|
| FR-009 | Each report becomes exactly one issue in the project repository, titled from its kind and the first line of its description. | Not built |
| FR-010 | The issue is labelled with the report's kind (bug, feature or word) and as filed from the app. | Not built |
| FR-011 | The issue body holds the description, expected result, screen, app version and build, the telemetry snapshot, and the capture's passages with translations and word breakdowns (006-error-and-feature-reports FR-014). | Not built |
| FR-012 | The translated view and the original screenshot are shown inline in the issue, stored apart from the repository's main history, and visible only to people with access to the repository. | Not built |
| FR-013 | The server confirms a report once it holds it durably, then creates the issue within 5 minutes, retrying until it succeeds. | Not built |
| FR-014 | Issue creation is idempotent per report id: retries never create a second issue. | Not built |
| FR-018 | After confirmation, the report's images and data are removed from the phone and the report is marked sent (006-error-and-feature-reports FR-006). | Not built |

### Telemetry on the server

| ID | Requirement | Status |
|---|---|---|
| FR-015 | The owner can list telemetry events and errors from a computer, filtered by time, install, stage and outcome, without touching the phone. | Not built |
| FR-016 | Telemetry sent contains only what 007-telemetry-logging FR-005 allows. | Not built |
| FR-017 | The server deletes telemetry 90 days after receipt. | Not built |

### Key Entities

- **Install**: random id and the key the build carries. Nothing identifies a person.
- **Delivery state** (on the phone, per report and per telemetry entry): waiting or sent.
- **Receipt**: the server's confirmation that an item is held durably.

## Success Criteria

| ID | Criterion | Status |
|---|---|---|
| SC-001 | Online, 95% of reports appear as issues within 1 minute of saving, over 20 trials. | Not built |
| SC-002 | A report filed offline appears within 1 minute of the connection returning, with 0 lost in 20 trials that include a force-quit. | Not built |
| SC-003 | 0 duplicate issues across 20 sends whose confirmation was dropped. | Not built |
| SC-004 | After a report is sent, 0 of its images remain on the phone. | Not built |
| SC-005 | Online, telemetry is queryable on the server within 1 minute of recording, over 20 trials. | Not built |
| SC-006 | 0 duplicate telemetry entries across 20 sends whose confirmation was dropped. | Not built |
| SC-007 | 5 of 5 requests without a valid install key are rejected and store nothing. | Not built |
| SC-008 | Capture-to-view time with delivery running shows no perceptible regression (yes/no). | Not built |
| SC-009 | The owner can triage a report from its issue alone, with no cable and no script (yes/no). | Not built |

## Assumptions

- Sole owner/developer; no consent UI.
- The repository is private. Sending passage text or images to it is a destination
  `.specify/memory/constitution.md` principle I does not yet name; approving this spec includes
  amending principle I to name the owner's private repository as a destination for reports.
- Report images are kept until the owner deletes them; no report data is deleted automatically.
  Deleting an issue does not delete its images; the owner removes them from the repository.
- The wired pull tools (`tools/pull_feedback.sh`, `tools/pull_telemetry.sh`) and the backlog merge
  in `tools/backlog.py` are removed when this spec is Met; the issue list is where reports are
  triaged.

## Platform Notes (iOS)

- The server is a Cloudflare Worker with R2 object storage, used for telemetry and as the
  holding area before an issue exists. It holds the repository credential as a secret and commits
  report images to a dedicated orphan branch. The install key is a build setting; the install id is created on first launch.
- Upload uses a background-capable session so items send when the app is not open.
