# Phone checks

Advisory. Everything the simulator and the Mac can check is automated or listed in `tasks.md` and run by
`tools/test.sh`; this file holds only what needs a person with the phone. Never report one as passed unless the
owner ran it.

- A week of daily sessions on the real list feels neither too easy nor too hard, and familiarity moves the way the
  owner expects. Open; judgement.
- Typing pinyin with the system keyboard on a write-the-reading card is comfortable (no tones needed). Open.
- The first card appears within 0.5 s and the next within 0.3 s on the real list, read from the debug
  timings line (unmeasured on the phone until the owner runs it). Open.
- The migration keeps the owner's real list: every word, sighting and familiarity is there after installing. Open.
- Story 10: the on-device model's comments on Chinese sentences read sensibly (right or wrong, one line on the main
  problem), also for a sentence in tone-free pinyin. Open; judgement.
- Story 10: the time from submitting a sentence to its comment, read from the debug timings line (`comment-ms`); it sets
  the comment's latency budget. Unmeasured. Open.
