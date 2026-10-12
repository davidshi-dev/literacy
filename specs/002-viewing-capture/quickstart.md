# Device checklist: Viewing Capture and Sharing

Core logic is covered by `swift test` (`UprightImageTests`, `ShareIntakeTests`, `PDFPagesTests`,
`TextPassagesTests`, `CaptureSessionTests`, `StoreLocationTests`, `CollectorTests`,
`NoNetworkTests`). The screens, camera, share sheet and memory need the simulator or the phone.

| # | Where | Check | Expected | Covers | Result |
|---|---|---|---|---|---|
| D1 | Phone | Install over the existing build with words in To Learn; open the app; relaunch | Every earlier word and sighting is present both times; the old private store files are gone | `004-keyboard-translate-and-capture` FR-020 | Open |
| D2 | Sim | Open the app | To Learn has a floating translucent bottom bar whose centre button is a camera icon, larger than any other control | FR-012, FR-013 | Sim ✓ |
| D3 | Phone | Tap the photo button, then tap it again | The camera opens on the first tap, the button becomes a shutter, the second tap opens the translated view over the photo, words are collected; 2 taps | FR-003, FR-013, FR-014, FR-002, SC-002, SC-003 | Open |
| D4 | Phone | Open the camera and tap its close control; then take a photo and close the translated view | Closing the camera returns to To Learn; closing the translated view returns to the camera (it does not take another photo by itself) | FR-015 | Open |
| D5 | Phone | Refuse camera permission, then tap the photo button | A message explains how to allow it; nothing is collected | Edge cases | Open |
| D6 | Phone | Take photos of a sign with the phone sideways and upside down | Text is recognized and shown upright | FR-005 | Open |
| D7 | Sim | Open Setup | It explains the camera and sharing | FR-004 | Sim ✓ (camera only; sharing added with the share extension) |
| D8 | Phone | Photos → Share → literacy on a photo of text | The translated view shows in the sheet; the photo in Photos is unchanged | FR-006, FR-010 | Open |
| D9 | Phone | Share 12 images at once | The first 10 are paged and a notice says 2 were skipped | FR-007 | Open |
| D10 | Phone | Share a 3-page PDF from Files | Each page opens as a translated view, paged | FR-016 | Open |
| D11 | Phone | Select text in Notes and share it | Passages with translations, no crop; the sightings show "Reading" | FR-017, FR-001 | Open |
| D12 | Phone | Share a page from Safari; share a bare link from Messages | The page's text is translated; the bare link is declined with a message and nothing is loaded | FR-018, FR-008 | Open |
| D13 | Phone | Share an image together with a video; share a non-PDF file | The unsupported item is declined with a message; the image is still read | FR-008 | Open |
| D14 | Phone | Share and photograph something with no learning-language text | The "language not detected" prompt; nothing collected | Edge cases | Open |
| D15 | Phone | Share a 12-megapixel photo with the translation model loaded | The sheet is not killed for memory; note the peak from Xcode | Edge cases | Open |
| D16 | Phone | Airplane mode: photograph and share | Both work and translate | FR-011 | Open |
| D17 | Phone | Photograph and share a page of printed text, then look at the sightings | Passage, reading, translation and crop are kept; sightings show "Viewing" | FR-001, FR-009 | Open |
| D18 | Sim | Run `tools/simulator_checks.sh` after a debug-loaded photo and a share | No stored image larger than a crop in the app or group container | FR-009, SC-005 | Open |
| D19 | Phone | Time 5 photos and 5 screenshots of comparable text, camera photo to translated view | Photos are ≤ 1 s slower on average | SC-001 | Open |
| D20 | Phone | Photograph 20 indoor pieces of printed text | ≥ 90% of readable words are collected | SC-004 | Open |
| D21 | Phone | Right after installing the update, share a photo before opening the app | The sheet says to open literacy once and creates no store; after opening the app, every earlier word is present | `004-keyboard-translate-and-capture` FR-020 | Open |
| D22 | Phone | Assign the "Translate Photo" Shortcut to the Action button; press it from the Home Screen, from inside the app on To Learn, and while a capture is showing | The app opens on the camera each time, shows a 3, 2, 1 countdown, takes the photo and shows the translated view; no tap needed | FR-019, SC-003 | Open |
| D23 | Phone | In the camera, pinch to zoom on small print, tap on the text, then take the photo | Zoom follows the fingers and shows its level; a square marks the tapped point and the text sharpens; the photo is as sharp and as zoomed as the preview | FR-020, FR-021 | Open |
