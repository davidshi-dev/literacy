# Tasks

Only open tasks; finished ones are in git history. Kit tasks are test-first.

- [ ] [Story 3] `BacktestTests.runsEveryPulledReport`: before the run, with `LITERACY_API_URL` and `LITERACY_OWNER_KEY` in the environment, download the word reports not yet in `backlog/inbox/` as `<id>.json` and `<id>.png`; without them or offline, replay what is there and print why; test the download step with a `URLProtocol` stub (`008-recognition-quality` Story 3). The test is enabled when the inbox has cases or the variables are set.
- [ ] ⚑ Owner, once: Worker secret `OWNER_KEY` = `openssl rand -hex 32`, kept in the password manager and exported as `LITERACY_OWNER_KEY` on the Mac. Add the step to `007-telemetry-logging/plan.md` "Server setup".
- [ ] When the delivery checks below pass: set Stories 1 and 3 here and `008-recognition-quality` Story 3; remove `tools/pull_feedback.sh`, the wired-pull behaviour in Story 3, `applyPulledManifest`, `pulled.json` handling and every reference (CLAUDE.md, the phone note, `008-recognition-quality` tasks, code comments).
- [ ] [P] Update the backtest check in `008-recognition-quality/tasks.md` to fetch from the server instead of `tools/pull_feedback.sh`.
