# Tasks

Only open tasks; finished ones are in git history. Kit tasks are test-first.

- [ ] [Story 3] `BacktestTests.runsEveryPulledReport`: before the run, with `LITERACY_API_URL` and `LITERACY_OWNER_KEY` in the environment, download the word reports not yet in `backlog/inbox/` as `<id>.json` and `<id>.png`; without them or offline, replay what is there and print why; test the download step with a `URLProtocol` stub (`008-recognition-quality` Story 3). The test is enabled when the inbox has cases or the variables are set.
- [ ] [Story 3] When one backtest run has downloaded its cases from the live server (the owner key is in `~/.config/literacy/owner-key`, mode 600; export it as `LITERACY_OWNER_KEY` for the run, never print it): set Story 3 here and `008-recognition-quality` Story 3; remove `tools/pull_feedback.sh`, the wired-pull behaviour in Story 3, `applyPulledManifest`, `pulled.json` handling and every reference (CLAUDE.md, the phone note, `008-recognition-quality` tasks, code comments).
- [ ] [P] Update the backtest check in `008-recognition-quality/tasks.md` to fetch from the server instead of `tools/pull_feedback.sh`.
