# Tasks

Only open tasks; finished ones are in git history. Kit tasks are test-first.

- [ ] When the delivery checks below pass: set Story 4's status in `spec.md`; remove `tools/pull_telemetry.sh`, the wired-pull behaviour in Story 1 and every reference to it (CLAUDE.md, the phone note, plan, code comments), and reword Story 1's week and 5-minute targets to the server query.
- [ ] Mac, after the first deploy: `curl` a batch to the live Worker, then query it in Grafana by install, stage and outcome → queryable within 1 minute; a resend does not double it.
- [ ] Mac: read the `literacy-r2` lifecycle rule → `telemetry/` deleted after 90 days.
- [x] [Story 6] Failing tests in `LiteracyKitTests`: a declared event records with its values, the time, install id and app version added; an undeclared field, a wrong type, a choice outside its list or an id over 64 characters drops the whole event and records one error event naming the declaration and field; there is no free-text field type; recording off the main thread adds under 1 ms on the caller.
- [x] [Story 6] Implement `Events/EventDeclaration`, `Events/EventValue` and `Events/EventRecorder` in LiteracyKit, storing through the existing `TelemetryStore` folders so durability, caps, the sent/rejected folders and delivery are unchanged.
- [x] [Story 4] Query by event name, field value, install and time: extend `tools/telemetry.py` with `--event`, `--where field=value`, `--install`, `--days`; the engine is asked only for time, name and install (documented SQL); `--where` and `--limit` apply on the Mac to the fetched rows (fetch bound 1000, reported when reached); a value with a single quote is refused; tests check the SQL and the filtering.
- [x] [Story 5] Build `TelemetryDisclosure` from the declarations; the existing test checks every declared field is named, and a new declaration with no other change appears on the screen.
- [ ] [Stories 1, 2, 3] Move capture, error and benchmark events onto declarations; keep their JSON shape so stored and delivered events still decode; delete the dedicated types and the duplicate disclosure list.
- [x] [Story 7] Declare the usage events (`UsageEvents`) and record each at its action; the keyboard session (suggestions shown and used, written by the extension) and a report filed (its kind, from `FeedbackStore.add`, the one place every report passes) are included; a simulator flow performs each action once and reads the recording stand-in: exactly one event of that name (`DeliveryFlowsUITests` test05, test08; `KeyboardFlowsUITests`).
