# Spec 012: Conversation Practice (Speak With a Voice Tutor)

**Status**: Draft idea, not clarified or approved.
**Depends on**: 010-word-practice (which words are due, and recording answers).

A 5–10 minute spoken conversation a day with an AI voice tutor in the learning language. The tutor
steers the talk so the user hears and says words from their own To Learn list, especially ones due
for practice, and gives feedback on pronunciation and tones. Reading builds recognition; this
builds speaking and listening with the same words. Everything runs on the phone.

**Decisions** (owner):
- The tutor is the phone's on-device AI; nothing leaves the device.
- There is no separate shadowing exercise; the tutor asks the user to repeat phrases they said
  poorly.

## User Stories

- **US1 (P1) Have a short daily conversation that uses my words**: FR-001–FR-005.
- **US2 (P1) Get feedback on my pronunciation and tones**: FR-006–FR-008, FR-013.
- **US3 (P2) Review the conversation afterwards**: FR-009, FR-010.

## Edge Cases

- The user answers in the native language → the tutor answers, then repeats the idea in the
  learning language and asks the user to try.
- The user doesn't understand → a "slower" and a "show text" control; the text shows the reading.
- Too few words in the list → the tutor uses common beginner words.
- Noisy room or no microphone permission → typing replaces speaking; tone feedback is off.
- Phone without on-device AI, or with it turned off → conversation is unavailable and says why;
  the rest of practice is unaffected.

## Requirements

- **FR-001**: The user starts a conversation from practice; it lasts until the user ends it, with a
  target length (5 or 10 minutes) shown as progress.
- **FR-002**: Before starting, the user may pick a topic or let the tutor choose one.
- **FR-003**: The tutor speaks the learning language at the user's level, judged from familiarity
  of their words, and uses up to 10 of the user's due words in the conversation.
- **FR-004**: The user replies by speaking; their speech is shown as text with its reading.
- **FR-005**: Each due word the user understands or says correctly counts as a right answer in
  010-word-practice; a word the tutor had to explain counts as wrong.
- **FR-006**: After each user turn, syllables with a wrong tone are marked with the expected tone.
- **FR-007**: The user can tap any marked syllable to hear it said correctly and try again.
- **FR-008**: The tutor corrects at most one mistake per turn so the conversation keeps flowing.
- **FR-009**: At the end, a summary lists words practised, tones most often wrong, and new words
  the tutor used.
- **FR-010**: New words the tutor used that the user tapped are added to the To Learn list as
  conversation sightings.
- **FR-011**: The conversation, speech recognition, speech and tone feedback run on-device and
  work offline; nothing is sent.
- **FR-012**: Audio is not stored after the conversation ends.
- **FR-013**: When a user turn has several wrong tones, the tutor says the phrase and asks the user
  to repeat it once before moving on.

## Success Criteria

- **SC-001**: The tutor answers within 2 s of the user stopping speaking in 90% of turns.
- **SC-002**: ≥ 80% of due words chosen for a conversation are used in it.
- **SC-003**: Tone marking agrees with a native speaker's judgement on ≥ 85% of syllables in a test
  set.

## Assumptions

- v1: English native, Simplified Chinese learning; tone feedback is Chinese-specific and lives
  behind the learning-language layer.
