# Tasks: Error and Feature Reports

**Input**: plan.md, data-model.md, contracts/literacykit-api.md, quickstart.md. Depends on 007's
`TelemetryStore.recent(_:)`.

Kit tasks are test-first (constitution IV).

## Phase 1: Filing, listing and the wired pull (US1, US2)

- [x] T001 Test + implement `FeedbackReport` and file-backed `FeedbackStore` (add, list newest
  first, update, delete, apply pulled manifest) in `Packages/LiteracyKit/Sources/LiteracyKit/Feedback/`
- [x] T002 [US1] `ReportView` form + ladybug button on the translated view and the To Learn list;
  window snapshot for "Attach this screen"
- [x] T003 [US1] `ReportsListView` (read, edit, delete, pulled badge) under More → Reports
- [x] T004 `tools/pull_feedback.sh` + `tools/backlog.py`: pull, dedupe into `docs/backlog.md`, push
  `pulled.json`
- [x] T005 App applies `pulled.json` on launch
- [x] T006 Device check: file two reports, pull, confirm backlog rows and image deletion
- [x] T007 [US2] `FeedbackReport.timings: String?` → `telemetry: [TelemetrySnapshotEntry]?` in
  `FeedbackStore.swift` (Codable field swap only); `tools/backlog.py` renders the new field
- [x] T008 [US2] `App/Feedback/ReportButton.swift`: `ReportDraft` fetches
  `TelemetryStore.app.recent(10)` when Report is tapped and passes it to the saved `FeedbackReport`
- [x] T009 [US2] `App/Feedback/ReportsListView.swift`: render the attached snapshot summary lines
- [ ] T010 ⚑ Device checklist quickstart.md R1–R4

## Phase 2: Not yet tasked (needs owner approval)

Attaching the translated view (FR-005), the sent state (FR-006) and automatic delivery (US3,
FR-008–FR-012), pending the server spec.
