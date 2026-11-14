# Tasks

Only open tasks; finished ones are in git history. Kit tasks are test-first.

- [ ] `.github/workflows/server.yml`: on push to `main` touching `server/**`, run `npm ci && npm test` in `server/`, then `npx wrangler deploy` with `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID` repository secrets. Does not run on other branches.
- [ ] ⚑ Owner, once: the steps in `plan.md` "Server setup" (secrets, the R2 lifecycle rule, the deploy token, `Config/Server.xcconfig`, Grafana).
- [ ] [Story 4] After the first deploy, run each starter query in `plan.md` in Grafana and fix any that the Analytics Engine SQL dialect rejects.
- [ ] When the delivery checks below pass: set Story 4's status in `spec.md`; remove `tools/pull_telemetry.sh`, the wired-pull behaviour in Story 1 and every reference to it (CLAUDE.md, the phone note, plan, code comments), and reword Story 1's week and 5-minute targets to the server query.
- [ ] Mac, after the first deploy: `curl` a batch to the live Worker, then query it in Grafana by install, stage and outcome → queryable within 1 minute; a resend does not double it.
- [ ] Mac: read the `literacy-r2` lifecycle rule → `telemetry/` deleted after 90 days.
- [ ] [Story 6] Failing tests in `LiteracyKitTests`: a declared event records with its values, the time, install id and app version added; an undeclared field, a wrong type, a choice outside its list or an id over 64 characters drops the whole event and records one error event naming the declaration and field; there is no free-text field type; recording off the main thread adds under 1 ms on the caller.
- [ ] [Story 6] Implement `Events/EventDeclaration`, `Events/EventValue` and `Events/EventRecorder` in LiteracyKit, storing through the existing `TelemetryStore` folders so durability, caps, the sent/rejected folders and delivery are unchanged.
- [ ] [Story 4] Failing Worker tests, then a `Backend` interface in `server/src/backend.ts` with the Analytics Engine adapter behind it: `telemetry.ts` stores the raw event in R2 and hands each new event to the backend; a fake backend in the tests proves a replacement changes no route code.
- [ ] [Story 4] Query by event name, field value, install and time: extend `tools/telemetry.py` with `--event`, `--where field=value`, `--install`, `--days`; a test with a fixture response checks the SQL it builds.
- [ ] [Story 5] Build `TelemetryDisclosure` from the declarations; the existing test checks every declared field is named, and a new declaration with no other change appears on the screen.
- [ ] [Stories 1, 2, 3] Move capture, error and benchmark events onto declarations; keep their JSON shape so stored and delivered events still decode; delete the dedicated types and the duplicate disclosure list.
- [ ] [Story 7] Declare the usage events listed in the spec and record each at its action; a simulator flow performs each action once and reads the recording stand-in: exactly one event of that name.
- [ ] [Story 4] A second backend adapter (ClickHouse or InfluxDB, when chosen) with its own Worker test, to prove the interface; write it only when one is chosen.
- [ ] [Story 2] #86: one error-reporter shape for capture, practice and the alarm; a practice session and an alarm challenge record their handled errors (test first: an alarm card's failed delete writes an error event).
