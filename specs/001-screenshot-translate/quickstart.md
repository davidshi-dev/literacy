# Quickstart & Validation: Screenshot Translate

## Prerequisites

- Xcode 27, XcodeGen, Python 3.11+ (only to rebuild the dictionary).
- Paid Apple Developer account signed into Xcode; App Group `group.<bundle-prefix>.literacy`.
- iPhone on iOS 26+ with an Action button or Back Tap.

## Build & unit tests (no device)

```sh
cd Packages/LiteracyKit && swift test          # all LiteracyKit tests on the Mac
cd ../.. && xcodegen generate                    # creates literacy.xcodeproj
xcodebuild -scheme Literacy -destination 'generic/platform=iOS' build
```

Expected: tests pass; app builds.

Rebuild the dictionary (only when updating CC-CEDICT):

```sh
python3 tools/build_dict.py --download   # writes Packages/LiteracyKit/Sources/LiteracyKit/Resources/cedict.sqlite
```

## Device checklist (constitution IV — run before calling the feature done)

| # | Check | Expected | Spec |
|---|---|---|---|
| D1 | Create the "Translate Screen" Shortcut, bind to Action button | Shortcut appears; binding saved | US4 |
| D2 | Open a WeChat/Weibo/web screen with Chinese, press trigger | Translated view in < 3 s, English over each passage | US1, SC-001 |
| D3 | Press-and-hold / toggle | Original shown, then English again | FR-004 |
| D4 | Airplane mode, repeat D2 | Still works | FR-005, SC-006 |
| D5 | Tap a passage, select 2 words, save | ≤ 3 taps; both in To Learn with pinyin, definition, sentence, crop | US2, SC-003 |
| D6 | Save one of those words again from another screen | Single entry, 2 sources | FR-012 |
| D7 | Merge two words; split a word | Rows refresh with lookups | FR-009 |
| D8 | Push a word back twice, then bring forward | now → later → rarely → now | US3 |
| D9 | Search by 汉字, by "tianqi", by "weather" | Matching entries shown | FR-015 |
| D10 | Screen with no Chinese | "No Chinese text found" | Edge case |
| D11 | Remove Chinese language pack, capture | Original shown + download banner; word sheet works | Edge case |
| D12 | Inspect app container (Xcode → Devices → Download Container) | No full screenshots; only crops | SC-005 |

## Reference set (SC-002, SC-004)

Collect 20 real screenshots (chats, web, social, menus) into
`Packages/LiteracyKit/Tests/Fixtures/reference/` (gitignored — may contain private content), with
a `expected.json` of passage texts and word splits. `swift test --filter ReferenceSetTests`
reports recognition coverage (target ≥ 90%) and correct-split rate (target ≥ 85%); the test is
skipped when the folder is empty.
