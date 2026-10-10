# Testing the keyboard without the phone

The keyboard is checked in layers, fastest first. Run the first two after every change; the third
before installing on the phone.

| Layer | What it catches | Run | Time |
|---|---|---|---|
| Unit tests (`Packages/LiteracyKit`, one test target per keyboard target) | Typing and search logic, the controller (modes, long-press meaning, resets), the pinyin engine and its accuracy | `cd Packages/LiteracyKit && swift test` | seconds |
| Flows on the simulator (`UITests/KeyboardFlowsUITests`) | What the user does: typing, choosing, long press, the list, hold space, search, stale state when the host changes | `tools/keyboard_checks.sh` | ~3 min |
| The phone | Typing feel, speed, memory, real translation, haptics | `quickstart.md` Phone checks | you |

## How the flows work

- **The host is the app itself** (`App/Testing/KeyboardTestHost.swift`, DEBUG only, opened with the launch
  argument `-keyboard-test-host`): one text field that *asks for this keyboard* by choosing its input mode
  (`textInputMode`), and a line showing the field's text. Safari is not used: its start page, focus changes
  and relaunches made the first version of these tests fail for reasons unrelated to the keyboard, and
  cycling keyboards with the globe key can land on the wrong one.
- **The script prepares the simulator** (`tools/keyboard_checks.sh`): it builds, enables the keyboard in the
  simulator's keyboard list, reinstalls the app and kills the old keyboard process (the simulator keeps
  running the previous build otherwise). It writes the keyboard list only when it differs and restarts the
  simulator when it does.
- **Elements have identifiers** (`typed-line`, `meaning`, the arrow's labels) and keys are found by label;
  the tests tap by coordinate as a thumb would, after waiting for the keyboard to stop sliding up. A tap during
  the slide lands on the page behind it and dismisses the field.
- **A failing flow leaves evidence** in `/tmp/literacy-keyboard-shots`: `FAILED-<test>.png` (the screen) and
  `.txt` (every element on it). Read the screenshot first: it showed a stale `ni ni hao ma` that was the
  bug.
- **A check that has never failed proves little.** When adding a flow, break the behaviour once and see it
  fail.

## What the simulator can't tell you

No translation packs (a long press on a phrase says "No translation available"), no Full Access prompt,
no haptics, and no phone-speed typing or memory. Those stay Phone checks.

## Found by these flows

- The keyboard's pinyin engine is shared by every new session, so letters left by the last session showed
  up again in the next field (`ni ni hao ma`).
- Reading the host field's identifier trapped when the host left it unset, which killed the keyboard on the
  first keystroke.
- A long-press meaning stayed on after the list closed and replaced the typed text in the bar.

## Not done yet, and worth doing

- **Snapshot tests of the keyboard's SwiftUI view** (for example
  [swift-snapshot-testing](https://github.com/pointfreeco/swift-snapshot-testing)) would catch layout
  regressions (dead space, clipped text, corner fit) in a second, with no keyboard running. It needs the
  view moved out of the extension target into a package target, and references recorded on a pinned
  simulator.
- [KeyboardExtAX](https://github.com/Nikitosina/KeyboardExtAX) reads a running keyboard extension's
  accessibility tree directly by bundle identifier; useful if the host's view of the keyboard ever stops
  being enough.
- The keyboard opening with its top row cut off (sometimes, on the phone) could not be reproduced on the simulator: the flows measure the keyboard's real height on every appearance and pass on the old code too. They would catch a recurrence of a short keyboard; the fix is the standard one for keyboard extensions (self-sizing on, a 999-priority height asserted at every appearance and layout, no safe-area inset).
- The test simulator is `iPhone 17`. An erased `iPhone 17 Pro` stopped being offered the keyboard (the system doesn't list it after the erase); the script names the simulator in its first argument.
- A fresh, dedicated simulator (`tools/keyboard_checks.sh "Some Name"` creates one) did not offer this
  keyboard to the host in a first try; find out why before relying on it.
