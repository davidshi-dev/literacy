# Spec 014: Practice Feed (Scroll Your Own Words)

**Status**: Draft idea, not clarified or approved.
**Depends on**: 010-word-practice (sessions and cards).

An endless vertical feed, like a short-video app, where every item is a card or a passage built
from the user's own words. It replaces doomscrolling with practice: the same thumb habit, but each
swipe reviews a word.

## User Stories

- **US1 (P1) Scroll an endless feed of my words**: FR-001–FR-004.
- **US2 (P1) Answering in the feed counts as practice**: FR-005, FR-006.
- **US3 (P2) Know how long I've scrolled**: FR-007, FR-008.

## Edge Cases

- Nothing due → the feed shows passages of known words and new words, so it never ends empty.
- To Learn list empty → the feed explains how words are collected.

## Requirements

- **FR-001**: The feed shows one item per screen; a swipe moves to the next.
- **FR-002**: Items are 010-word-practice cards of the enabled kinds, mixed with passages: one of
  the user's sightings with its crop, reading and translation, to read without answering.
- **FR-003**: Due words come first; after them, new words and older words, so the feed never ends.
- **FR-004**: Swiping past an unanswered card skips it without grading.
- **FR-005**: Answered cards count as practice like any session.
- **FR-006**: A double-tap on a passage marks every word in it as seen today without grading.
- **FR-007**: The feed shows time spent today and words practised today.
- **FR-008**: The user can set a daily feed limit (off by default); reaching it shows a stop
  screen that can be dismissed.

## Success Criteria

- **SC-001**: The next item appears within 0.2 s of a swipe.
- **SC-002**: ≥ 1 in 3 items is a card that counts as practice.

## Assumptions

- No ads, no other people's content; the feed sends nothing.
