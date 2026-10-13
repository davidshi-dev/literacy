# Spec 013: Conversation Practice (Speak With a Voice Tutor)

**Status**: Draft idea, not clarified or approved. **Depends on**: word practice (due words and
answers).

A 5–10 minute spoken conversation a day with an on-device AI tutor in the learning language. The
tutor steers the talk so the user hears and says words from their own To Learn list, especially
ones due, and gives feedback on pronunciation and tones. Reading builds recognition; this builds
speaking and listening with the same words.

**Decisions** (owner):
- The tutor is the phone's on-device AI; nothing leaves the device.
- There is no separate shadowing exercise; the tutor asks the user to repeat phrases said poorly.

## User Stories

- **US1 (P1) Have a short daily conversation that uses my words**: FR-001–FR-005.
- **US2 (P1) Get feedback on my pronunciation and tones**: FR-006–FR-009.
- **US3 (P2) Review the conversation afterwards**: FR-010, FR-011.
- **US4 (P2) Works without the network**: FR-012, FR-013.

## Edge Cases

- The user answers in the native language → the tutor answers, then says the idea in the learning
  language and asks the user to try.
- Too few words in the list → the tutor uses common beginner words.
- No microphone permission or a noisy room → the user types instead; tone feedback is off.
- A phone without on-device AI, or with it turned off → conversation is unavailable and says why.

## Requirements

| ID | Requirement |
|---|---|
| FR-001 | The user starts a conversation from practice; it runs until they end it, with a target length (5 or 10 minutes) shown as progress. |
| FR-002 | The user may pick a topic or let the tutor choose one. |
| FR-003 | The tutor speaks at the user's level, judged from the familiarity of their words, and works in up to 10 of their due words. |
| FR-004 | The user replies by speaking; their speech is shown as text with its reading aid. |
| FR-005 | Each due word the user understands or says correctly counts as a right practice answer; a word the tutor had to explain counts as wrong. |
| FR-006 | After each user turn, syllables with a wrong tone are marked with the expected tone. |
| FR-007 | Tapping a marked syllable plays it said correctly. |
| FR-008 | When a turn has several wrong tones, the tutor says the phrase and asks the user to repeat it once before moving on. |
| FR-009 | The tutor corrects at most one mistake per turn besides that repeat. |
| FR-010 | "Slower" and "show text" controls are always available; shown text includes the reading aid. |
| FR-011 | At the end, a summary lists words practised, the tones most often wrong, and new words the tutor used; tapping a new word adds it to the To Learn list. |
| FR-012 | The tutor, speech recognition, speech and tone feedback run on-device and work offline; nothing is sent. |
| FR-013 | Audio is not stored after the conversation ends. |

## Success Criteria

| ID | Criterion |
|---|---|
| SC-001 | The tutor starts answering within 2 s of the user stopping speaking in 90% of turns; generation runs off the main actor. |
| SC-002 | ≥ 80% of the due words chosen for a conversation are used in it. |
| SC-003 | Tone marking agrees with the reference tones on ≥ 85% of syllables in a recorded test set. |

## Assumptions

- v1: English native, Simplified Chinese learning; tone feedback is language-specific and sits
  behind the learning-language layer.
- A new word added from the summary is a new way into the To Learn list; the constitution's
  collection rule must name it before approval.
