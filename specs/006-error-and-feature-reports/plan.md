# Implementation Plan: Error and Feature Reports

**Spec**: [spec.md](spec.md) | **Depends on**: 007 `TelemetryStore.recent(_:)`

## Summary

Reports are already built as `FeedbackStore` (LiteracyKit `Feedback/`), `ReportView`/`ReportButton`
and `ReportsListView` (App `Feedback/`), and `tools/pull_feedback.sh` + `tools/backlog.py`. Filing
copies `TelemetryStore.app.recent(10)` into the report. Remaining work (translated-view image,
sent state, automatic delivery) is untasked until the owner approves the spec and the server spec
exists.

## Constitution Check

| Principle | Status | Evidence |
|---|---|---|
| I. On-device & private | ✅ for now | Reports leave the phone only through the wired pull; automatic delivery needs the server spec, which amends this principle |
| II. Apple frameworks first | ✅ | Foundation only |
| III. Shared core | ✅ | `FeedbackStore` in LiteracyKit; screens are adapters |
| IV. Test-first core | ✅ | `FeedbackStoreTests`; device checklist R1–R4 |
| V. Simplicity | ✅ | No delivery code until specified |

## Structure

```text
specs/006-error-and-feature-reports/  plan.md, data-model.md, research.md, quickstart.md, contracts/, tasks.md
Packages/LiteracyKit/Sources/LiteracyKit/Feedback/FeedbackStore.swift
App/Feedback/ReportButton.swift, ReportsListView.swift
tools/pull_feedback.sh, tools/backlog.py
```
