# Phone checks

Advisory. Everything the simulator and the Mac can check is automated or listed in `tasks.md` and run by
`tools/test.sh`; this file holds only what needs a person with the phone. Never report one as passed unless the
owner ran it.

- No network: captures work with the phone in airplane mode. Seen on the phone earlier.
- Timing: read the timings in telemetry for a real capture and compare with the simulator's budgets (view within 1.5 s; first translation under 1.5 s; collection within 2 s). Open.
- Real-world recognition and word splits on your own screens: the reference set (`ReferenceSetTests`, needs the screenshots in `Fixtures/reference/`) is the measure. Open.
- The Action button starts the Translate Screen intent and the view opens. Open.
