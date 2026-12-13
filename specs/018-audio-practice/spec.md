# Spec 018: Audio Practice (Listen Like an Audiobook)

**Status**: Draft, clarified (owner 2026-12-13), not yet approved · Not met (0 of 3 stories met)
**Depends on**: word practice (due words), speak words (the learning-language voice), conversation
practice (the on-device AI, for stories).

Hands-free practice for commuting, walking or cooking. The app reads the user's due words aloud with
their meanings and the passages they met them in, or a short story written from those words, like
an audiobook made from their own list.

**Decisions** (owner):
- Audio practice is a mode in Practice; the user picks 5, 10 or 20 minutes.
- Word mode is built first; story mode follows once word mode is met.

## User Stories

### Story 1: Listen to my due words hands-free (P1) · Not met

- Audio practice is chosen from Practice with a length (5, 10 or 20 minutes).
- Word mode plays, for each due word: the word, a pause to recall it, its meaning in the native
  language, then the passage where it was met, read slowly.
- The screen shows the text being read (word, meaning, passage, or story sentence and its translation),
  so every spoken part can also be read.
- Playback continues with the screen locked and shows the current word on the lock screen.
- Speech uses on-device voices and works offline.
- Listening is exposure, not an answer: it does not move schedule or familiarity.
- Targets:
  - Audio starts within 1 s of play.
  - A 10-minute session plays through with the screen locked without stopping (yes/no).

### Story 2: Listen to a short story built from my words (P2) · Not met

- Story mode plays a short story in the learning language, written on-device from up to 10 due words
  and words the user knows, then its translation sentence by sentence.
- After a story, the app lists the due words it used.
- Targets:
  - The story starts within 10 s of play; it is written off the main actor.
  - ≥ 90% of a story's words are due or at familiarity 3 or higher.

### Story 3: Control it without looking (P2) · Not met

- Headphone and lock-screen controls: play/pause, next item, repeat item.
- Playback speed is 0.75×, 1× or 1.25×.

## Edge Cases

- No words due → new words, then words practised longest ago.
- No voice for the learning language → audio practice is disabled and says why.
- A phone without on-device AI → story mode is unavailable and says why; word mode works.
- A call or another app's audio interrupts → playback pauses and resumes at the same item.

## Assumptions

- Nothing is recorded or sent; stories are not kept after playback.
