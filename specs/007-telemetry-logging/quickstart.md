# Phone checks

Advisory. Everything the simulator and the Mac can check is automated or listed in `tasks.md` and run by
`tools/test.sh`; this file holds only what needs a person with the phone. Never report one as passed unless the
owner ran it.

- `tools/pull_telemetry.sh` over USB brings the phone's telemetry; a week of use leaves every capture and error present and a failure can be understood in under 5 minutes (a person's time). Open.
- Debug timings line and benchmark on the phone give plausible numbers. Open.
- After the server is deployed, leave the phone offline for a day of captures, then online: the day's telemetry is in Grafana within a minute, none missing. Open.
