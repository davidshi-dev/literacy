# Tasks 016: App Gate Practice

Phone notes are in `quickstart.md` (advisory).

## Story 2: one question queue with the alarm (012 Story 2)

- [x] Q1 Kit test, then code: an alarm answer for a word removes that word's card from the prepared cards
  (under the gate's lock; the card on the blocking screen stays). `Gate/Gate.swift`, `Alarm/AlarmChallenge.swift`
  or the alarm's services.
- [x] Q2 Kit test, then code: answers given on the blocking screen are saved (`recordPractice`) before the alarm
  chooses its cards; the alarm's first card keeps its target (012 Story 2) and the work stays off the main actor.
- [x] Q3 Kit test, then code: a refill never puts a word into the prepared cards twice (`Gate.refill`).
- [x] Q4 The blocking screen's path is unchanged (`Gate.shield`, `Gate.answer` untouched).

## #121 (owner, 2026-11-20)

- [x] R2 Kit test, then code: five wrong answers in a row on one app lock that app for the set lockout time; a right answer resets the run; Off locks nothing; other apps unaffected.
- [x] R1 Kit test, then code: Literacy prepares cards for the opens still ahead today from each gated app's count (no fixed deck size); when the prepared cards run out, the wrong-answered ones come again first reshuffled, then the right-answered ones, never the same card twice in a row; each re-ask picks afresh whether it shows the right or a wrong meaning, a wrong one differing from last time (`Gate`, `GatePreparer`).
- [ ] R3 App: the lockout setting in gate setup (Off, 5, 15, 30 min, default 15) and the locked blocking screen; a flow covers both.
