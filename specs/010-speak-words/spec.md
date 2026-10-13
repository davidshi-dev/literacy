# Spec 010: Speak Words

**Status**: Implemented · the owner heard D1–D7 and D10 on the phone; D9 (no voice) passes as a Sim check, D1 and D2 partly, D8 (interruption) is a Unit check not written yet. FR-013 and SC-005 are planned (owner-approved, not built). **Depends on**: 001-screenshot-translate-and-capture (translated view, word
sheet, To Learn list and detail), 005-language-selection (learning language).

The user can hear the learning language read aloud wherever they read it: a passage or a word on
the translated view, and a word in the To Learn list. Hearing a word beside its reading aid and
definition helps it stick, and a word is often first met in writing with no idea how it sounds.

**Decisions** (owner):
- Speaking covers the translated view (passages and words) and the To Learn list and detail, including the example sentences in a word's detail. There
  is no practice or review mode yet; a later one reuses this behaviour.
- Speech is always on request: a tap on a speak control. Nothing speaks by itself.

## User Stories

Each story's checks are its requirements below.

- **US1 (P1) Hear a word**: FR-001–FR-003, FR-012, FR-005–FR-008.
- **US2 (P1) Hear a passage on the translated view**: FR-004–FR-008.
- **US3 (P2) Speech follows the language and the phone**: FR-009–FR-011.

## Edge Cases

- No voice for the learning language installed → FR-010.
- Phone silent switch on → speech still plays, as for media the user asked for.
- A call, alarm or other app's audio interrupts → speech stops and is not resumed.
- Passage mixes languages → the whole text is spoken in the learning language's voice.
- Phone set to another language than the learning language → speech is still in the learning language.

## Requirements

| ID | Requirement | Status |
|---|---|---|
| FR-001 | Each word row in the word sheet has a speak control that speaks that word. | Met |
| FR-002 | Each To Learn list row has a speak control that speaks that word without opening the detail. | Met |
| FR-003 | The word detail has a speak control for the word. | Met |
| FR-004 | A passage's sheet has a speak control that speaks the passage's original text. | Met |
| FR-012 | Each sighting's sentence in a word's detail has a speak control that speaks the sentence. | Met |
| FR-005 | Speech is in the learning language set in the app, at a natural pace, using that language's own voice, whatever language the phone is set to. | Met |
| FR-006 | Starting speech while other speech is playing stops the earlier one. | Met |
| FR-007 | The control of the item being spoken shows it is speaking, and tapping it stops the speech. | Met |
| FR-008 | Leaving the screen or closing the sheet stops speech. | Met |
| FR-009 | Which voice speaks comes from the learning language, never from the screens (005-language-selection FR-005). | Met |
| FR-010 | When no voice is available for the learning language, the speak controls are disabled and say why, once, where the user can install a voice. | Built (D9) |
| FR-011 | Speech works offline once a voice is installed and sends no text off the phone. | Met |
| FR-013 | Whether a voice is available is worked out once per learning language and screen, not once per speak control or per redraw. | Planned (D11) |

## Success Criteria

| ID | Criterion | Status |
|---|---|---|
| SC-001 | From the list, hearing a word takes 1 tap and starts within 0.5 s. | Met |
| SC-002 | On the translated view, a word or passage is heard within 2 taps of the passage. | Met |
| SC-003 | With no voice installed, 0 speak controls start speech and 100% say why. | Built (D9) |
| SC-004 | Speech works in airplane mode. | Met |
| SC-005 | Drawing a 100-row list makes at most 1 voice lookup, and scrolling makes none (yes/no). | Planned (D11) |

## Assumptions

- The pronunciation is the voice's own reading of the text, not a recording, and can be wrong
  for rare words or names.
- One voice per language; choosing or tuning voices, speed or repeat is out of scope.
- Speaking a definition or translation (native language) is out of scope.

## Platform Notes (iOS)

The system speech synthesizer with the phone's installed voices (Chinese voices may need
downloading in Settings → Accessibility → Spoken Content); no third-party code.
