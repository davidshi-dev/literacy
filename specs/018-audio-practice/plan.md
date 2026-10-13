# Plan 018: Audio Practice

## Approach

- `AudioSession` in LiteracyKit (`Practice/`): builds the play list for word mode (due words, then new,
  then longest unpractised; research R1) or story mode, and plays it through `Speaker`'s queue; keeps
  the current item for resume after an interruption. Listening records nothing.
- `StoryWriter`: asks `TextGenerating` (R3) for a story from due and known words, checks word coverage
  with the language's segmenter, splits it into sentences with translations (the pipeline's translator)
  and lists the due words used.
- `Speaker` gains a queue of (text, language, rate, pause) and speed (0.75×, 1×, 1.25×).
- App: `App/Audio/AudioPracticeView` (length, mode, play controls), now-playing info and remote
  commands (R2).

## Constitution Check

- I On-device: system voices and the on-device model; nothing recorded or sent. Pass.
- II Apple frameworks: AVFoundation, MediaPlayer remote commands, Foundation Models. Pass.
- III Shared core: play list, story check and queue in the kit; `TextGenerating` shared with
  conversation and character hooks. Pass.
- IV Test-first, no phone: `AudioSessionTests` (order, pauses, interruption resume, no answers recorded)
  with the fake synthesizer; `StoryWriterTests` with a fake generator; a simulator flow with
  `-uitest-voice present` and `-uitest-generator story`. Pass.
- V YAGNI: no downloads, no saved stories. Pass.
- VI Fewest taps: play in 2 taps from practice. Pass.

## Layout

- `Packages/LiteracyKit/Sources/LiteracyKit/Practice/AudioSession.swift`, `StoryWriter.swift`.
- `Packages/LiteracyKit/Sources/LiteracyKit/Generation/TextGenerating.swift` (first of the three specs to be built
  adds it), `OnDeviceGenerator.swift`.
- `Speech/Speaker.swift`: queue and rate.
- `App/Audio/AudioPracticeView.swift`; background audio mode in `project.yml`.
- `App/Testing/UITestProfile.swift`: `FakeGenerator`, `-uitest-generator`.
