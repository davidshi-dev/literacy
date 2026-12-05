# Spec 013: Conversation Practice (Speak With a Voice Tutor)

**Status**: Approved (owner, 2026-11-28) · Not met (0 of 4 stories met)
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
  from the summary stays in To Learn with the tutor's sentence it was used in (owner, 2026-11-28).
- The model's right or wrong judgement of each due word is shown in the summary, where the user can flip
  it; answers are saved when the summary closes (owner, 2026-11-28).
- Microphone permission is asked when the first conversation starts, and speech recognition permission
  too if the system requires it (owner, 2026-11-28).
- Every action in a conversation can also be said, not only tapped: "add this to my To Learn list",
  "slower", "show text", "end" (owner, 2026-11-28).

## User Stories

### Story 1: Have a short daily conversation that uses my words (P1) · Not met

- The user starts a conversation from practice; it runs until they end it, with a target length (5
  or 10 minutes) picked before it starts and shown as progress; reaching it does not end the talk.
- The user may pick a topic (optional text, typed or said, no preset list) or leave it empty and let the tutor choose one.
- The tutor speaks at the user's level, judged from the familiarity of their words, and works in up
  to 10 of their due words.
- The user replies by speaking or by typing (the reading aid, e.g. pinyin, is accepted); a spoken reply is
  shown as text with its reading aid.
- "Slower" and "show text" controls are always available; shown text includes the reading aid.
- Each due word the user understands or says correctly counts as a right practice answer; a word the
  tutor had to explain counts as wrong. The answers are saved when the summary closes.
  A word talked about from its own page ("Talk about this word") counts the same, due or not, and with no topic typed the word is the topic.
- A daily reminder (owner's open question; this is the recommended option, not yet approved): in practice's settings the user picks a
  reminder time; it is off until set, and turning it on asks for notification permission (no other permission). A local notification
  fires at that time only on days with due words (the next 7 days are planned each time the app opens and each time it leaves the foreground, so a day that practice emptied does not fire). Tapping it opens Talk
  with that day's due words, the same screen as practice's Talk button. Clearing the time removes the reminders.
- Every control can also be used by saying it: slower, show text, end, and adding a word to To Learn.
  A spoken command does what its button does and is not taken as a reply; the model tells a command
  from a reply, and a command shows on screen as done (e.g. "Added 喝水") with undo.
  The talk has one way to end: the End button, saying "end" and Done are one action that stops the talk and
  shows the summary. Its undo is "Keep talking" on the summary, until the summary is closed. A failed Add
  in the summary says so.
- "Add this to my To Learn list" adds the word the user names; with no word named, the tutor reads
  back the new words from its last line and the user picks one by saying or tapping it.
- Microphone permission is asked when the first conversation starts, and speech recognition permission too if the system requires it.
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
  used; tapping a new word adds it to the To Learn list with the tutor's sentence it was used in.
- Each due word is shown as right or wrong as the tutor judged it; tapping it flips the judgement before the
  summary closes.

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
- A word added during a conversation or from its summary is a way into the To Learn list named by constitution principle I (5.5.0).
