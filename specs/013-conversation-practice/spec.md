# Spec 013: Conversation Practice (Speak With a Voice Tutor)

**Status**: Draft idea, not clarified · Not met (0 of 4 stories met)
**Depends on**: word practice (due words and answers).

A 5–10 minute spoken conversation a day with an on-device AI tutor in the learning language. The
tutor steers the talk so the user hears and says words from their own To Learn list, especially ones
due, and gives feedback on pronunciation and tones. Reading builds recognition; this builds speaking
and listening with the same words.

**Decisions** (owner):
- The tutor is the phone's on-device AI; nothing leaves the device.
- There is no separate shadowing exercise; the tutor asks the user to repeat phrases said poorly.
- A conversation starts from a Talk entry in practice, from a daily nudge built on that day's due words,
  or from a word in To Learn ("talk about this word") (owner, 2026-11-28).
- Voice first: the tutor speaks and the user answers aloud; text stays hidden until "show text", and
  typing is always possible (owner, 2026-11-28).
- Tone feedback is core to v1, marked on the repeat step, where the expected phrase is known; a free
  reply gets a word check only (owner, 2026-11-28).
- Turns alternate: the microphone opens when the tutor stops speaking and closes when the user pauses
  (owner, 2026-11-28).
- Tone accuracy is measured on short phrases the owner reads once; the audio stays off git
  (owner, 2026-11-28).
- The on-device model writes the tutor's lines and also judges the user's answers: whether a due word was
  understood or said right, what to correct and when to ask for a repeat. Tone marks still come from
  the app's own tone check, since the model sees only text (owner, 2026-11-28, after probe 2 showed the
  model marking correct answers wrong).
- Before this spec is approved, a phone probe measures the on-device model in Chinese: availability,
  context size, reply time and sample turns (owner, 2026-11-28).
- The summary is a brief shown once at the end; once it is closed nothing of the conversation is kept
  (no transcript, audio or summary). Its practice answers still move the due words, and a word added
  from the summary stays in To Learn (owner, 2026-11-28).

## User Stories

### Story 1: Have a short daily conversation that uses my words (P1) · Not met

- The user starts a conversation from practice; it runs until they end it, with a target length (5
  or 10 minutes) shown as progress.
- The user may pick a topic or let the tutor choose one.
- The tutor speaks at the user's level, judged from the familiarity of their words, and works in up
  to 10 of their due words.
- The user replies by speaking or by typing (the reading aid, e.g. pinyin, is accepted); a spoken reply is
  shown as text with its reading aid.
- "Slower" and "show text" controls are always available; shown text includes the reading aid.
- Each due word the user understands or says correctly counts as a right practice answer; a word the
  tutor had to explain counts as wrong.
- Targets:
  - The tutor starts answering within 2 s of the user stopping speaking in 90% of turns; generation
    runs off the main actor.
  - ≥ 80% of the due words chosen for a conversation are used in it.

### Story 2: Get feedback on my pronunciation and tones (P1) · Not met

- When a reply has a mistake, the tutor says the phrase and asks the user to repeat it once before
  moving on; in the repeat, syllables with a wrong tone are marked with the expected tone, and tapping
  one plays it said correctly.
- Besides that repeat, the tutor corrects at most one mistake per turn.
- Targets:
  - Tone marking agrees with the expected tones on ≥ 85% of syllables in the owner's recorded phrases.

### Story 3: Review the conversation afterwards (P2) · Not met

- At the end, a brief summary (not kept once closed) lists words practised, the tones most often wrong, and new words the tutor
  used; tapping a new word adds it to the To Learn list.

### Story 4: Private and offline (P2) · Not met

- The tutor, speech recognition, speech and tone feedback run on-device and work offline; nothing
  is sent.
- Audio is not stored after the conversation ends.

## Edge Cases

- The user answers in the native language → the tutor answers, then says the idea in the learning
  language and asks the user to try.
- Too few words in the list → the tutor uses common beginner words.
- No microphone permission or a noisy room → the user types; tone feedback is off for typed turns.
- A phone without on-device AI, or with it turned off → conversation is unavailable and says why.

## Assumptions

- v1: English native, Simplified Chinese learning; tone feedback is language-specific and sits
  behind the learning-language layer.
- A word added from the summary is a new way into the To Learn list; the constitution's collection
  rule must name it before approval.
