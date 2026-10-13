# Research 018: Audio Practice

## R1 Speaking two languages in one queue

- **Decision**: extend speak words' `Speaker` with a queue of utterances, each with its language
  (learning or native), rate and a trailing pause. Word mode is a list of (word, pause 3 s, meaning in
  the native voice, passage at 0.8× rate). The native voice comes from the native language.
- **Rationale**: one speech owner keeps "starting speech stops the earlier one" true everywhere.

## R2 Background and lock-screen control

- **Decision**: playback audio session (spoken audio) with the background audio mode; the current item
  and controls go to the system's now-playing info and remote commands.
- **To verify**: speech synthesis keeps running with the screen locked for 10 minutes (the background
  audio mode covers synthesized speech).

## R3 Stories from the on-device model

- **Decision**: a `TextGenerating` protocol in LiteracyKit with an on-device adapter (the system's
  Foundation Models), shared with conversation practice and character hooks. The prompt gives up to 10
  due words and a list of known words and asks for 6–10 short sentences using only them; the kit then
  checks coverage (target ≥ 90% due or familiarity ≥ 3) and regenerates once if it falls short.
- **Rationale**: the owner chose on-device AI; generation is checked by the kit, not trusted.
