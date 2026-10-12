# Spec 017: Audio Practice (Listen Like an Audiobook)

**Status**: Draft idea, not clarified or approved.
**Depends on**: 010-word-practice (due words), 012-conversation-practice (the on-device AI, for
stories).

Hands-free practice to listen to while commuting, walking or cooking. The app reads the user's
due words aloud with their meanings and the passages they met them in, or a short story written
from those words, like an audiobook made from their own list.

## User Stories

- **US1 (P1) Listen to my due words hands-free**: FR-001–FR-005.
- **US2 (P2) Listen to a short story built from my words**: FR-006, FR-007.
- **US3 (P2) Control it without looking**: FR-008, FR-009.

## Edge Cases

- No words due → new words, then words practised longest ago.
- Phone without on-device AI → story mode is unavailable and says why; word mode works.
- Audio interrupted by a call or another app → playback pauses and resumes from the same item.

## Requirements

- **FR-001**: The user starts audio practice from practice and picks a length (5, 10 or 20
  minutes).
- **FR-002**: Word mode plays, for each due word: the word, a pause to recall it, its meaning in
  the native language, then the passage where it was met, read slowly.
- **FR-003**: Playback continues with the screen locked and shows the current word on the lock
  screen.
- **FR-004**: Words are spoken by on-device speech; nothing is downloaded during playback.
- **FR-005**: Listening counts as exposure, not as an answer: it does not move schedule or
  familiarity.
- **FR-006**: Story mode plays a short story in the learning language, written on-device from up
  to 10 due words and words the user knows, then its translation sentence by sentence.
- **FR-007**: After a story, the app lists the due words it used.
- **FR-008**: Headphone and lock-screen controls: play/pause, next item, repeat item.
- **FR-009**: Playback speed can be set (0.75×, 1×, 1.25×).

## Success Criteria

- **SC-001**: Audio starts within 2 s of pressing play (word mode) and 10 s (story mode).
- **SC-002**: A 10-minute word session plays through with the screen locked without stopping
  (yes/no).
- **SC-003**: ≥ 90% of a story's words are due or at familiarity 3 or higher.

## Assumptions

- Nothing is recorded or sent; stories are not kept after playback.
