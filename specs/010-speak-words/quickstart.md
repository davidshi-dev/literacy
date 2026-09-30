# Device checklist: Speak Words

Core logic is covered by `swift test` (`SpeakerTests`). Sound needs the phone.

| # | Where | Check | Expected | Covers | Result |
|---|---|---|---|---|---|
| D1 | Phone | In To Learn, tap the speaker on a row | The word is spoken in Chinese within 0.5 s, row stays in the list, icon shows stop while speaking | FR-002, FR-005, FR-007, FR-009, SC-001 | Phone ✓ |
| D2 | Phone | Tap the same icon while it speaks; tap another row's icon while one speaks | First stops; second replaces the first | FR-006, FR-007 | Phone ✓ |
| D3 | Phone | Open a word's detail and tap its speaker; go back | Word is spoken; going back stops it | FR-003, FR-008 | Phone ✓ |
| D4 | Phone | Capture a screen, tap a passage; tap the speaker on the passage, then on a word row | Passage text, then the word, spoken in Chinese; ≤ 2 taps from the passage | FR-001, FR-004, SC-002 | Phone ✓ |
| D5 | Phone | Close the word sheet while speaking | Speech stops | FR-008 | Phone ✓ |
| D6 | Phone | Phone language set to another language than Chinese (English is fine); silent switch on | Still Chinese, still audible | FR-005 | Phone ✓ |
| D7 | Phone | Airplane mode | Speech still works | FR-011, SC-004 | Phone ✓ |
| D8 | Phone | Start speech, then take a call or start a timer | Speech stops and does not resume; other audio resumes after | Edge cases | Open |
| D10 | Phone | Open a word's detail with several sightings; tap the speaker beside a sentence, then another | That sentence is spoken in Chinese; the second replaces it | FR-012 | Phone ✓ |
| D9 | Phone | Remove the Chinese voice (or use a phone without one) | Speaker icons disabled, one notice on each screen saying how to add a voice | FR-010, SC-003 | Open |
| D11 | Phone | Scroll a 100-row To Learn list with debug mode's counters or Instruments | No voice lookup while scrolling; speak controls still work and still disable with no voice | FR-013, SC-005 | Open |
