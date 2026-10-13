# Spec 010: Speak Words

**Status**: Implemented · Partly met (0 of 3 stories met). The owner heard words, passages and
sentences on the phone; the no-voice state passes as a simulator check; interruption and several
edge cases are not written as checks.
**Depends on**: screenshot capture (translated view, word sheet, To Learn list and detail) and
language selection (the learning language).

The user can hear the learning language read aloud wherever they read it: a passage or a word on
the translated view, and a word in the To Learn list. Hearing a word beside its reading aid and
definition helps it stick, and a word is often first met in writing with no idea how it sounds.

**Decisions** (owner):
- Speaking covers the translated view (passages and words) and the To Learn list and detail,
  including the example sentences in a word's detail. There is no practice or review mode yet; a
  later one reuses this behaviour.
- Speech is always on request: a tap on a speak control. Nothing speaks by itself.

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed; what is not yet true or checked is
under **Open**.

## User Stories

### Story 1: Hear a word (P1) · Partly met

- Each word row in the word sheet has a speak control that speaks that word.
- Each To Learn list row has a speak control that speaks that word without opening the detail.
- The word detail has a speak control for the word, and each sighting's sentence in the detail has
  one that speaks the sentence.
- From the list, hearing a word takes 1 tap and starts within 0.5 s.

**Open:** met on the phone; the unit tests cover speak, toggle, replace, finish and stop; the
simulator flows for the controls are not all written.

### Story 2: Hear a passage on the translated view (P1) · Partly met

- A passage's sheet has a speak control that speaks the passage's original text.
- On the translated view, a word or passage is heard within 2 taps of the passage.
- Speech is in the learning language set in the app, at a natural pace, using that language's own
  voice, whatever language the phone is set to.
- Starting speech while other speech is playing stops the earlier one. The control of the item being
  spoken shows it is speaking, and tapping it stops the speech. Leaving the screen or closing the
  sheet stops speech.

**Open:** as Story 1. The interruption case (a call or alarm stops speech, not resumed) is a unit
check not written yet.

### Story 3: Speech follows the language and the phone (P2) · Partly met

- Which voice speaks comes from the learning language, never from the screens.
- When no voice is available for the learning language, the speak controls are disabled and say why,
  once, where the user can install a voice. With no voice installed, 0 controls start speech and 100%
  say why.
- Speech works offline once a voice is installed, sends no text off the phone, and works in airplane
  mode.
- Whether a voice is available is worked out once per learning language and screen, not once per
  speak control or per redraw. Drawing a 100-row list makes at most 1 voice lookup, and scrolling
  makes none.

**Open:** the no-voice state passes as a simulator check. The once-per-language lookup is built and
unit-tested with a counting fake; its simulator check is not written.

## Edge Cases

- No voice for the learning language installed → the controls are disabled and say why.
- Phone silent switch on → speech still plays, as for media the user asked for.
- A call, alarm or other app's audio interrupts → speech stops and is not resumed.
- Passage mixes languages → the whole text is spoken in the learning language's voice.
- Phone set to another language than the learning language → speech is still in the learning language.

## Assumptions

- The pronunciation is the voice's own reading of the text, not a recording, and can be wrong
  for rare words or names.
- One voice per language; choosing or tuning voices, speed or repeat is out of scope.
- Speaking a definition or translation (native language) is out of scope.

## Platform Notes (iOS)

The system speech synthesizer with the phone's installed voices (Chinese voices may need
downloading in Settings → Accessibility → Spoken Content); no third-party code.
