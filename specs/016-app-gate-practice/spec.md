# Spec 016: App Gate Practice (Cards Before Distracting Apps)

**Status**: Approved · Met (3 of 3 stories met)
**Depends on**: word practice (choose-the-meaning cards, grading), word of the hour (when the list is empty).

The user picks apps they open too often. Opening one of them first asks word cards, right on the
screen that blocks the app; enough right answers open it for a set time, then it is blocked again.
Each further open the same day costs more cards, so the reflex to scroll turns into review and gets
dearer the more it is fed.

**Decisions** (owner):
- A gated app opens after 5 right answers; each further open of that app the same day adds 5
  (5, 10, 15 …). Each app keeps its own count; every count goes back to 5 at midnight.
- One allowed time applies to every gated app. It counts the time the app is actually in use, not the time
  since it was opened. When it runs out while the app is in use, the app is
  blocked at once, and getting back in is the next open.
- There is no pause and no way around the cards: leaving the blocked screen leaves the app closed.
  Removing an app from the gate in setup still works.
- The card is answered on the blocking screen itself: a yes/no card asking whether the word has the
  meaning shown, answered with a Yes or a No button, one tap each.
- A wrong answer does not count. Five wrong answers in a row on one app signal guessing and lock that app out
  for a while (owner, 2026-11-20).

## User Stories

### Story 1: Choose which apps are gated (P1) · Met

- Gate setup is the App gate tab of the bottom bar (002), and only there.
- Setup asks the phone's permission to block apps, then the user picks gated apps from the system's
  app picker; the picker can be reopened to add or remove apps.
- The user sets the allowed time once for every gated app: 5, 15 or 30 minutes, default 15.
- The user sets the guessing lockout once for every gated app: Off, 5, 15 or 30 minutes, default 15.
- Setup shows each gated app's cards for the next open today.
- Permission refused or withdrawn → setup says gating is off and why, with a way to ask again.

**Open**: phone-only: the system's app picker listing the real apps, and a chosen app that stops matching after an
iOS update reading as a new app.

### Story 2: Answer cards on the blocking screen to open a gated app (P1) · Met

- Opening a gated app outside its allowed time shows the blocking screen with a word card: the word,
  one meaning asking whether it is the word's ("Does it mean …?"), the cards still needed, and Yes and No.
  Half the cards show the word's own meaning, the others a wrong meaning drawn as practice draws
  choose-the-meaning distractors; which one a card shows is not predictable.
- A right answer counts one and the next card replaces it; a wrong one says so with the word's reading (pinyin for
  Chinese) and its right meaning, and the next card comes. Answers count as practice for the word.
- A word answered at the alarm (012) is not asked here until it is next due: its card leaves the prepared
  cards when the alarm answer is saved. A card already on the blocking screen stays. The prepared cards hold
  each word once. Filler words that are not in the user's list have no schedule and can repeat.
- Each time Literacy opens it prepares enough cards for each gated app's open in progress and its next two.
  When they run out before Literacy is opened again, the cards answered wrong are asked again first, in a new random order,
  then the cards answered right; never the same card twice in a row. Each time a card is asked again it chooses again
  whether to show the right meaning or a wrong one, and a wrong one differs from the one it showed last time.
- Five wrong answers in a row on one app's blocking screen lock that app for the lockout time set in setup: the
  blocking screen says it is locked for guessing and until when, and asks no cards until then. A right answer
  starts the run again. Other gated apps are not affected; with the lockout Off nothing is locked.
- The card shows the word without its reading aid.
- When no card is ready, the blocking screen says so and that opening Literacy once prepares cards.
- When the last right answer cannot lift the block, the blocking screen says the app couldn't be opened and to
  open Literacy to fix app blocking. The answers given still count and no more cards are asked; the app opens
  the next time Literacy is opened once blocking works.
- Reaching the needed count lifts the block for that app for the allowed time of use and raises its next
  count by 5. Leaving the app before the time is used up keeps what is left for coming back; time left unused is taken back by the next day at the latest.
- When the allowed time runs out with the app in use, the blocking screen covers it at once.
- Targets:
  - The card is on the blocking screen as soon as it shows (no wait for the app to start).
  - Each answer takes 1 tap; the next card is drawn from a
    card prepared ahead, with no store query while the blocking screen waits (its time is measured,
    then budgeted).
  - No gated app is usable outside its allowed time (yes/no).

**Open**: phone-only: that the system really blocks a gated app and lifts the block, that the blocking screen
draws the card on its first frame (not measured; its time is the latency target), that a block covers an app already in
use and how late the system ends the allowed time, and that the time of use counts across midnight. The kit closes an
app when the monitor says its time of use is up (the system's usage threshold, one watch of a day per pass); what is
left of an app left unused is taken back when that watch ends, up to a day after the pass, not exactly at midnight.
That the deck of cards lasts and when it is refilled are also checked on the phone.

### Story 3: See how often I was gated (P2) · Met

- The progress screen (020) shows gates passed and cards answered (right or wrong) today and this calendar week. Practice no longer shows them (owner, 2026-12-05).
- Nothing is shown while no app is gated or nothing has been answered this week.

## Edge Cases

- To Learn list empty → cards come from the month's word-of-the-hour set, then common words.
- Leaving the blocking screen keeps the right answers given toward that open until it passes or
  midnight.
- iOS before 26.4 → setup says gating needs a newer iOS, and nothing is gated.
- An app in use across midnight keeps what is left of its allowed time; its next open counts from 5.
- The blocking screen cannot reach the word list in time → it shows the last prepared card.

## Assumptions

- Which apps are gated and when they were opened stay on-device; gating sends nothing.

## Platform Notes (iOS)

- Gating uses Screen Time (individual authorization). The blocking screen is a Screen Time shield
  whose content and buttons are this app's: Yes is the primary button and No the secondary
  button. Re-blocking at the end of the allowed time is a
  usage threshold on that app.
- A development install needs no Apple approval for Screen Time; an App Store release needs Apple's
  distribution entitlement, which is not guaranteed (release risk).
- The simulator may not run shields or thresholds; what it lacks is stood in for in UI flows.
