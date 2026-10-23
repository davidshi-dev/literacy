# Spec 010: Speak Words

**Status**: Implemented · Met (3 of 3 stories met). Every speak control, the timing, stopping on
leaving and on an interruption, the voice lookups, the voice's normal pace and the no-voice notice on
every screen with a speak control pass as unit tests or simulator checks. The owner heard words,
passages and sentences on the phone; the phone timing is unmeasured.
**Depends on**: screenshot capture (translated view, word sheet, To Learn list and detail) and
language selection (the learning language).

The user can hear the learning language read aloud wherever they read it: a passage or a word on
the translated view, and a word in the To Learn list. Hearing a word beside its reading aid and
definition helps it stick, and a word is often first met in writing with no idea how it sounds.

**Decisions** (owner):
- Speaking covers the translated view (passages and words) and the To Learn list and detail,
  including the example sentences in a word's detail.
- Speech is always on request: a tap on a speak control. Nothing speaks by itself.

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed; what is not yet true or checked is
under **Open**.

## User Stories

### Story 1: Hear a word (P1) · Met

- Each word row in the word sheet has a speak control that speaks that word.
- Each To Learn list row has a speak control that speaks that word without opening the detail.
- The word detail has a speak control for the word, and each sighting's sentence in the detail has
  one that speaks the sentence.
- Targets:
  - From the list, hearing a word takes 1 tap.
  - Speech is asked for within 0.5 s of the tap.

**Open:** the 0.5 s is checked against the stand-in synthesizer in the simulator and is unmeasured on the phone.

### Story 2: Hear a passage on the translated view (P1) · Met

- A passage's sheet has a speak control that speaks the passage's original text.
- Starting speech while other speech is playing stops the earlier one.
- The control of the item being spoken shows it is speaking, and tapping it stops the speech.
- Leaving the screen or closing the sheet stops speech.
- A call, an alarm or another app's audio that interrupts speech stops it, and it is not resumed.
- Targets:
  - On the translated view, a word or passage is heard within 2 taps of the passage.

**Open:** nothing is open in the simulator. How a call or alarm interrupts speech on the phone is unchecked.

### Story 3: Speech follows the language and the phone (P2) · Met

- Speech uses the voice of the learning language set in the app, at that voice's normal pace, whatever
  language the phone is set to.
- When no voice is available for the learning language, every speak control is disabled and one notice
  per screen says why and where to install a voice.
- After a voice is installed, the controls work when the user returns to the app, without restarting it.
- Speech works offline and in airplane mode once a voice is installed, and sends no text off the phone.
- Whether a voice is available is worked out once per learning language, not once per speak control
  or per redraw, and never on the main thread: the system's lookup can block (on 2026-10-22 it hung the
  app at launch until iOS killed it). Until it answers, the speak controls stay on.
- Targets:
  - With no voice installed, 0 controls start speech and every screen with a speak control says why.
  - Drawing a 100-row list makes at most 1 voice lookup, and scrolling makes none.

**Open:** working offline and in airplane mode is a phone note. The word sheet with the no-voice notice passes the
accessibility audit's description and hit-region checks at the largest text size; its text-clipped check flags the
passage text although it draws fully wrapped, so that check is not run there. That speech opens no connection is covered
by the no-network source scan.

## Edge Cases

- Phone silent switch on → speech still plays, as for media the user asked for.
- Other audio is playing → it is turned down while speech plays and comes back when speech ends.
- Passage mixes languages → the whole text is spoken in the learning language's voice.

## Assumptions

- The pronunciation is the voice's own reading of the text, not a recording, and can be wrong
  for rare words or names.
- One voice per language; choosing or tuning voices, speed or repeat is out of scope.
- Speaking a definition or translation (native language) is out of scope.

## Platform Notes (iOS)

The system speech synthesizer with the phone's installed voices (Chinese voices may need
downloading in Settings → Accessibility → Spoken Content); no third-party code.
