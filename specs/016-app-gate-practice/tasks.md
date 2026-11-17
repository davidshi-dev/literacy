# Tasks 016: App Gate Practice

Phone notes are in `quickstart.md` (advisory).

## Story 2: one question queue with the alarm (012 Story 2)

- [x] Q1 Kit test, then code: an alarm answer for a word removes that word's card from the prepared cards
  (under the gate's lock; the card on the blocking screen stays). `Gate/Gate.swift`, `Alarm/AlarmChallenge.swift`
  or the alarm's services.
- [x] Q2 Kit test, then code: answers given on the blocking screen are saved (`recordPractice`) before the alarm
  chooses its cards; the alarm's first card keeps its target (012 Story 2) and the work stays off the main actor.
- [x] Q3 Kit test, then code: a refill never puts a word into the prepared cards twice (`Gate.refill`).
- [x] Q4 The blocking screen's path gains no work (016 Story 2 targets): a test holds that the extension's read
  and answer touch only the shared defaults.
