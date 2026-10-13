# Spec 015: Practice Feed (Scroll Your Own Words)

**Status**: Draft idea, not clarified or approved. **Depends on**: word practice (sessions and
cards).

An endless vertical feed where every item is a card or a passage built from the user's own words.
It replaces doomscrolling with practice: the same thumb habit, but each swipe reviews a word.

## User Stories

- **US1 (P1) Scroll an endless feed of my words**: FR-001–FR-004.
- **US2 (P1) Answering in the feed counts as practice**: FR-005, FR-006.
- **US3 (P2) Know how long I've scrolled**: FR-007, FR-008.

## Edge Cases

- To Learn list empty → the feed explains how words are collected.

## Requirements

| ID | Requirement |
|---|---|
| FR-001 | The feed shows one item per screen; a swipe moves to the next. |
| FR-002 | Items are practice cards of the enabled kinds, mixed with passages: one of the user's sightings with its crop, reading and translation, to read without answering. |
| FR-003 | Due words come first, then new words, then words practised longest ago, so the feed never ends. |
| FR-004 | Swiping past an unanswered card skips it without grading. |
| FR-005 | Answered cards count as practice. |
| FR-006 | A double-tap on a passage marks its words as seen today without grading. |
| FR-007 | The feed shows time spent and words practised today. |
| FR-008 | An optional daily feed limit (off by default) shows a stop screen that can be dismissed. |

## Success Criteria

| ID | Criterion |
|---|---|
| SC-001 | The next item appears within 0.2 s of a swipe; the next 5 items are prepared ahead, off the main actor. |
| SC-002 | At least 1 in 3 items is a card that counts as practice (yes/no over 100 items). |

## Assumptions

- No ads and no other people's content; the feed sends nothing.
