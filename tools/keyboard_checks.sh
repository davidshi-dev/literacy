#!/bin/sh
# Runs the keyboard's flows on the simulator (UITests/KeyboardFlowsUITests): typing, choosing, long
# press, the list, hold space and search. Enables the keyboard, reinstalls the app, kills the old keyboard
# process (the simulator keeps running stale code otherwise) and keeps a screenshot of the main steps.
#
#     tools/keyboard_checks.sh ["iPhone 17 Pro"] [TestName]
#
# Screenshots: /tmp/literacy-keyboard-shots. A simulator has no translation packs, so the translated
# meaning of a phrase and phone-speed typing feel stay phone checks.
set -eu
cd "$(dirname "$0")/.."
NAME="${1:-iPhone 17 Pro}"
ONLY="${2:-}"
SIM=$(xcrun simctl list devices available | grep -F "$NAME (" | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
[ -n "$SIM" ] || { echo "no simulator named $NAME" >&2; exit 2; }
BUNDLE=com.davidshi.literacy

xcodegen generate >/dev/null
xcodebuild build-for-testing -scheme Literacy -destination "platform=iOS Simulator,id=$SIM" -derivedDataPath build \
  -only-testing:LiteracyUITests/KeyboardFlowsUITests > build/keyboard-checks-build.log 2>&1 \
  || { tail -20 build/keyboard-checks-build.log; exit 1; }

xcrun simctl boot "$SIM" 2>/dev/null || true
xcrun simctl bootstatus "$SIM" -b >/dev/null
xcrun simctl spawn "$SIM" defaults write .GlobalPreferences AppleKeyboards -array \
  "en_US@sw=QWERTY;hw=Automatic" "emoji@sw=Emoji" "com.davidshi.literacy.keyboard"
xcrun simctl terminate "$SIM" com.apple.mobilesafari 2>/dev/null || true
xcrun simctl uninstall "$SIM" "$BUNDLE" 2>/dev/null || true
xcrun simctl install "$SIM" build/Build/Products/Debug-iphonesimulator/Literacy.app
pkill -f LiteracyKeyboard 2>/dev/null || true
sleep 2
rm -rf /tmp/literacy-keyboard-shots build/keyboard-checks.xcresult

TARGET=LiteracyUITests/KeyboardFlowsUITests${ONLY:+/$ONLY}
status=0
xcodebuild test-without-building -scheme Literacy -destination "platform=iOS Simulator,id=$SIM" -derivedDataPath build \
  -only-testing:"$TARGET" -resultBundlePath build/keyboard-checks.xcresult > build/keyboard-checks.log 2>&1 || status=1
grep -E "Test Case .*(passed|failed)|error:" build/keyboard-checks.log | sed -E "s/.*(Test Case|error:)/\1/" | sort -u || true
echo "screenshots: /tmp/literacy-keyboard-shots"
exit $status
