# Capture latency: evidence and measurement plan (draft, not a spec)

Status: evidence and a plan for deciding whether the re-read earns its time. The design itself is
decided and lives in `spec.md` (Story 4): the re-read is a sanity check that
runs after the first render, at most 4 at a time, corrects a changed passage in place, only for
passages with learning-language text, with a 12 px margin. Nothing here is approved beyond that.
Delete this file once the experiment below has been run and `research.md` R10 holds the numbers.

## 1. What the re-read is today, checked against the code

- `CapturePipeline.updates` runs recognition, then awaits `recognizer.reread(...)`, then awaits the
  availability check, and only then calls `translate`, which yields the first `.ready`. So today the
  re-read, the availability check and the stored-translation lookup all sit before the first render.
  (Showing the passages first in screenshot capture, and the re-read after the first render here, remove that.)
- `PassageReread.wantsReread`: kept, `confidence < 1`, `containsLearnableText`. One Vision request
  per passage from its own box plus `Crop.padding` (24 px today, 12 px in Story 4), all started at
  once with no cap (`withTaskGroup`). The request uses the same languages (learning plus native when
  Vision supports it) and level (accurate, language correction on) as the first read.
- `choose` keeps the first text unless the re-read has learnable text, confidence higher than the first
  read's and no more characters. English-only passages fail `containsLearnableText` and are never
  attempted; that gate is unchanged.
- So the claim "per passage, not one whole-screen pass" is correct.

## 2. Evidence: measured versus hypothesised

| Claim | Source | Quality |
|---|---|---|
| Confidence is only 0.3 / 0.5 / 1.0; 70–85% of passages on three English-heavy Mac screens were below 1.0 | `research.md` R1, R10 | Measured, Mac, English-heavy, not the target language |
| Re-reading passages below 1.0 took 359–1396 ms for 15–51 crops; every passage 1108–1521 ms | R10 table | Measured on the Mac, before the learning-language gate, so it overstates a Chinese screen |
| About half of re-read passages read differently; some fixed (`Lakoaway` to `takeaway`), some broken (neighbour leakage) | R10 | Measured on English screens. "Fixed" and "broken" were judged by eye, counts not recorded |
| The one real Chinese backtest case (`0CED819E`): first read already right on its crop, re-read worse until the longer-text guard; 0 gained, 0 regressed | R10, Stories 3, 4 | n = 1, and the backtest replays the stored crop, not the whole screen the phone misread, so it cannot test the phone's failure. `backlog/inbox/backtest-results.json` says this case is `pass` while R10 says it still fails on the owner's correction: not reconciled |
| 5 simulator captures of one 15-passage Chinese screen (`Telemetry/*.event.json`): re-read on 8 passages, 4 changed, step ended 560–600 ms after recognition (recognition ended at 0.70–0.91 s) | Simulator telemetry, this Mac | Measured, but one screen, Mac CPU, no translation pack, and text is not recorded, so whether the 4 changes were fixes is unknown. Changed/attempted is the step's `done`/`total` |
| Re-read 0.5–0.7 s on the phone | `001 research.md` R4c | Stated, source capture not in the repo: unverified |
| Chinese re-read results on drawn screens | R10: "not yet measured"; the re-read checks are open (Sim) | Not measured |
| Any pulled phone telemetry with a `reread` step | Pulled report snapshots in `backlog/inbox` (2026-09-28/29) | None: they predate the re-read (first commit 2026-09-30) |
| The re-read story (benefit and cost; the old cost target was ≤ 300 ms) | `spec.md` | Built/open; the only cost numbers above (0.5–0.7 s) already exceed the old 300 ms; the target is now "adds 0 ms to the first render" plus "corrections ≤ 1 s after it" |

Conclusion on benefit: there is no measured evidence on a Chinese screen on the phone that the
re-read fixes more than it breaks. The cost is measured (about 0.5–0.6 s, sequential) and the
design above removes it from the first render, but not from the time until the text is settled.

## 3. The whole budget (what else sits before the first render)

Times are from the screenshot or from recognition's start unless noted. Phone = pulled reports and
R4; Sim = the five simulator events.

| Contributor | Observed | Source / quality |
|---|---|---|
| Decode and open the view | 31 ms (phone, old build); startup 62–78 ms (sim) | Measured |
| Recognition | phone 0.49–0.92 s (R4b: 0.4–1.1 s); sim 0.70–0.91 s | Measured |
| Re-read | sim 0.56–0.60 s; phone 0.5–0.7 s reported | Sim measured; phone unverified |
| Availability check | about 200 ms, runs beside recognition; ends with the re-read today because it is awaited after it | Code comment, not recorded as a duration |
| Engine warm-up | about 1 s cold (R4: 1.27–1.41 s); engine step ended 0.14–0.37 s (sim), 0.2–1.6 s (phone, R4c) | Measured; every capture repeats it today (001-screenshot-translate-and-capture Story 1 fixes it) |
| Stored-translation lookup | not recorded; bounded above by the whole 29-passage repeat taking 1.23 s | Unmeasured (no step) |
| First translation | 1.10–1.23 s warm, 1.76 s cold | R4c, measured |
| All translations | 0.28–0.35 s per passage, serial: 13.6 s for 30 new passages | R4b/R4c, measured |
| Crops | about 15–400 ms for 11–64 passages (gap between recognition and crop end in old summaries); 93–113 ms for 15 (sim) | Inferred from step end times |
| Collect | about 7–340 ms for 11–64 passages on a small list (same inference) | Inferred |

The first render today waits for recognition plus the re-read plus the later of the availability check
and stored lookup: about 1.3–1.6 s on the sim. After the decisions it should wait for recognition
only (0.5–1.1 s on the phone). The cost moves rather than disappears: each changed passage is
translated again (about 0.3 s of serial engine time each, so 4 changes on a 15-passage screen add
about 1.2 s to "all translated"), and a change is applied to the store after collection.

## 4. Options, for the record, and what happens if the experiment disappoints

| Option | Latency effect | Accuracy effect | Measured by |
|---|---|---|---|
| Decided: off the critical path, corrects in place, cap 4, 12 px margin | First render −0.5 to −0.6 s; text settles about 0.6–1 s later; +0.3 s engine time per changed passage | Same guards as today (Story 4); touched passages are never changed (Story 4) | 007-telemetry-logging Story 3 plus the experiment below |
| Fallback 1: tighter gate (only confidence 0.3, or only ≤ N characters) | Fewer crops, shorter settle time; sim: 8 attempted of 15 today | Fewer fixes; unknown which gate keeps the fixes | Same A/B, per gate |
| Fallback 2: remove the re-read | Saves the settle time and the extra translations; the first render is already unaffected | Loses the fixes, if any | The A/B shows net fixes of 0 or less |
| Fallback 3: on demand (tap, or when the owner reports a misread) | 0 on capture | Only the passages the owner cares about; fits the word-report flow | Owner uses Report word and re-read result |
| Not chosen: one whole-screen pass with other settings, re-reading only passages that disagree | About one more recognition (0.2–0.9 s) on every screen, worse than today for screens with few uncertain passages | Unknown | Not planned |

## 5. The experiment to decide (no new logging beyond 007-telemetry-logging Story 3)

1. Build with 007-telemetry-logging Story 3 and the spec 008 behaviour. Use it for real on the phone for at
   least 30 captures across 5 or more apps (Chinese screens, some English-heavy, some mixed).
2. Cost, from pulled telemetry (numbers only): per capture, re-read duration, attempted, changed,
   refused-by-guard, first-shown time, first-translation time, all-translated time. Decision rule for
   cost: median correction time ≤ 1 s after the first render (Story 4) and first-shown within 100 ms of
   recognition's end (001-screenshot-translate-and-capture Story 1). If missed, fallback 1 before touching the target.
3. Benefit needs text, which telemetry never holds. Use the Mac backtest: with the 20 reference
   screens (owner-supplied) and every misread word report that carries a full screen, run the
   backtest with the re-read on and off. Count passages fixed and passages made worse (the expected
   texts are in `expected.json`/the reports). Keep the re-read only if fixed minus worse is above 0
   over the set and the regression count stays 0 (Stories 3, 4). With fewer than about 10 misreads
   in the set the result is indicative only; say so in `research.md`.
4. Also compare the 12 px and 24 px margins on the same set: fewer neighbour-leak rejections
   by the Story 4 length guard means more fixes; stored crops must still show their passage.
5. Record the numbers in `research.md` R10 and either close Story 4 or change the gate.

## 6. Interpretations to confirm

- "Detected text and language" was read as the detected text plus its translation; no language
  re-detection is specified. The re-read only ever concerns the learning language: English-only
  passages are never re-read, and a mixed passage is re-read with the same recognition languages as
  the first read, so its English words are still read as before.
- The gate is unchanged, so this does not reduce the number of passages re-read; any latency saving
  comes from the move off the critical path, not from fewer reads.
