# Tasks 013: Conversation Practice

Units run in order; each is one worker run.

## Story 1: a short daily conversation that uses my words

Unit 1 (kit, no simulator):
- [x] T001 `TutorModel` protocol, `@Generable` turn, `FakeTutorModel`; `ConversationSession` turn loop: due-word
  choice (≤ 10, level from familiarity, beginner fallback), judgements held until the summary closes, commands
  (slower, show text, end, add word) with undo; tests incl. off-main generation.
- [x] T002 `SightingSource.conversation` with the tutor's sentence; `Collector` path; migration test on a store copy.

Unit 2 (kit, no simulator):
- [x] T003 `SpeechListening` + fake; turn-taking (mic opens when the tutor stops, closes on pause; typing always
  works); `SystemTutorModel`, `SystemSpeechListener` compile-checked.

Unit 3 (app, simulator):
- [x] T004 `ConversationView` from a Talk row in practice; permissions on first start; stand-ins in `UITestProfile`;
  flows: a scripted talk, typing, show text, slower, a spoken command and its undo.

Unit 3b (app, simulator):
- [x] T004b Before starting: a 5-minute target, shown as progress during the talk (reaching it does not end
  it); an optional topic the user types or says, else the tutor picks; speech recognition permission asked with the
  microphone if the listener needs it; flows.

Unit 5 (app, simulator):
- [x] T006 "Talk about this word" on the word sheet; daily nudge notification on due words; flows.

## Story 3: review the conversation (tones most often wrong wait for Story 2)

Unit 4 (app, simulator):
- [x] T005 `ConversationSummaryView`: practised words with flip, new words to add with their sentence; answers saved
  on close; flows.

## Story 2: pronunciation and tones (after R2 is settled with the owner)

- [ ] T007 `ToneChecking` behind the learning-language layer; the repeat step marks wrong tones, a tap plays the
  syllable; agreement test on the owner's phrases (off git).

## Story 4: private and offline

- [x] T008 Kit check: the conversation's speech, tutor and listener write no audio or transcript to disk and keep
  nothing after the talk ends (network is already held by `NoNetworkTests`).

## Phone checks (advisory)

- R1 context over 10 minutes; reply time; model quality of turns and judgements.

## Fixes (app differs from Story 1)

- [x] T009 #166 A talk opened from the reminder, word sheet or word detail keeps its session when the parent redraws
  (one way to host a talk, as practice does).
- [ ] T010 #170 No second turn while the tutor is answering: a reply sent then waits for, or is disabled until, the turn ends.
- [ ] T011 #169 With the microphone refused the tutor still speaks its lines; the user types.
