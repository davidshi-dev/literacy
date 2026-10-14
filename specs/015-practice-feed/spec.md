# Spec 015: Practice Feed (Scroll Your Own Words)

**Status**: Draft idea, not clarified · Not met (0 of 2 stories met)
**Depends on**: word practice (sessions and cards).

An endless vertical feed where every item is a card or a passage built from the user's own words.
It replaces doomscrolling with practice: the same thumb habit, but each swipe reviews a word.

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed; what is not yet true or checked is
under **Open**.

## User Stories

### Story 1: Scroll an endless feed of my words (P1) · Not met

- The feed shows one item per screen; a swipe moves to the next.
- Items are practice cards of the enabled kinds, mixed with passages: one of the user's sightings
  with its crop, reading and translation, to read without answering.
- Due words come first, then new words, then words practised longest ago, so the feed never ends.
- Answered cards count as practice; swiping past an unanswered card skips it without grading.
- A double-tap on a passage marks its words as seen today without grading.
- Targets:
  - The next item appears within 0.2 s of a swipe; the next 5 items are prepared ahead, off the
    main actor.
  - At least 1 in 3 items is a card that counts as practice (yes/no over 100 items).

### Story 2: Know how long I've scrolled (P2) · Not met

- The feed shows time spent and words practised today.
- An optional daily feed limit (off by default) shows a stop screen that can be dismissed.

## Edge Cases

- To Learn list empty → the feed explains how words are collected.

## Assumptions

- No ads and no other people's content; the feed sends nothing.
