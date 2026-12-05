# Plan 013: Conversation Practice

## Approach

- **Tutor** (kit, `Practice/Conversation/`): `ConversationSession` runs the turns. It picks up to 10 due words
  (word practice's scheduler, the level from their familiarity; common beginner words when too few), and asks a
  `TutorModel` for each turn. `SystemTutorModel` is one `LanguageModelSession` per conversation (FoundationModels,
  prewarmed when the screen opens), returning a `@Generable` turn: the tutor's line, whether the user's turn was a
  reply or a command (and which), each due word it judged right or wrong, and whether to ask for a repeat with the
  phrase to repeat. Probe 2 (2026-11-28): first token 1.5 s cold, 0.2-0.8 s warm, context 8192, ~130 tokens a turn,
  so a 10-minute talk may outgrow the context: the session restarts with a short recap when it nears the limit (R1).
- **Answers**: judgements are held in memory and become practice answers when the summary closes, after the user's
  flips. Nothing of the conversation is written before that.
- **Added words**: "add this" and the summary's tap go through `Collector` with a new `SightingSource.conversation`
  that holds the tutor's sentence (additive schema change, migration test on a copy of the store; constitution 5.5.0).
- **Speech in**: `SpeechListening` protocol; `SystemSpeechListener` uses `SpeechAnalyzer`/`SpeechTranscriber`
  (on-device, zh-CN), opened when the tutor stops speaking and closed on a pause. Speech out reuses `Speaker`
  (`SpeechSynthesizing`), with a slower rate for "slower". The learning-language layer gives the locale and the reading aid.
- **Tones** (Story 2): `ToneChecking` protocol behind the learning-language layer, run on the repeat step's audio
  against the expected phrase's tones. How it measures tones is open (R2) and settled with the owner before Story 2
  is dispatched; it is measured on the owner's recorded phrases (kept off git).
- **App** (`App/Conversation/`): `ConversationView` (progress bar, slower, show text, typing field, end) and
  `ConversationSummaryView` (practised words with flip, tones most often wrong, new words to add), entered from a
  Talk row in practice, "Talk about this word" on the word sheet, and a daily nudge notification on due words.
  Microphone permission is asked on the first start, speech recognition too if the system requires it; refused means typing only.
- **Stand-ins**: `FakeTutorModel`, `FakeSpeechListener` (scripted replies) and the existing `FakeVoices` in
  `UITestProfile` (`-uitest-conversation <script>`), since the simulator has no model voice input.

## Research

- R1 Context: measure tokens per turn over a 10-minute scripted talk on the phone; restart rule derived from it.
- R2 Tone check: candidate methods (pitch contour from the audio, a recognizer's per-syllable output, a bundled
  model) measured for agreement on the owner's phrases; the choice goes to the owner.

## Constitution Check

- I On-device: model, recognition, speech and tones run on the phone; nothing is sent; audio is not kept; only an
  added word and its sentence are stored (5.5.0). Pass.
- II Apple frameworks: FoundationModels, Speech, AVFoundation, UserNotifications. Pass (R2 may propose a model; that
  would need a reason and a licence entry).
- III Shared core: the session, judgements, commands and tone check are in the kit; screens render its state. Pass.
- IV Test-first, no phone: kit tests with the fakes; simulator flows with scripted turns. The model's quality and
  tone agreement are phone checks. Pass.
- V YAGNI: one language pair, no transcript, no history. Pass.
- VI Fewest taps: one tap or one spoken command per action. Pass.
