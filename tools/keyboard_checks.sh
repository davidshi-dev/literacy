#!/bin/sh
# Runs the keyboard's flows on the simulator (UITests/KeyboardFlowsUITests): typing, choosing, long
# press, the list, hold space and search. Enables the keyboard, reinstalls the app, kills the old keyboard
# process (the simulator keeps running stale code otherwise) and keeps a screenshot of the main steps.
#
#     tools/keyboard_checks.sh ["Literacy Keyboard Checks"] [TestName]
#
# It uses its own simulator, created on first use, so a simulator in a odd keyboard state (or the one you
# work in) is never in the way. Screenshots: /tmp/literacy-keyboard-shots. A simulator has no translation packs, so the translated
# meaning of a phrase and phone-speed typing feel stay phone checks.
set -eu
cd "$(dirname "$0")/.."
NAME="${1:-Literacy Keyboard Checks}"
ONLY="${2:-}"
SIM=$(xcrun simctl list devices available | grep -F "$NAME (" | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
if [ -z "$SIM" ]; then
  RUNTIME=$(xcrun simctl list runtimes available | grep -E "^iOS 26" | tail -1 | sed -E 's/.* - (com\.apple[^ ]*)$/\1/')
  SIM=$(xcrun simctl create "$NAME" com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro "$RUNTIME")
  echo "created simulator $NAME ($SIM)"
fi
BUNDLE=com.davidshi.literacy

xcodegen generate >/dev/null
xcodebuild build-for-testing -scheme Literacy -destination "platform=iOS Simulator,id=$SIM" -derivedDataPath build \
  -only-testing:LiteracyUITests/KeyboardFlowsUITests > build/keyboard-checks-build.log 2>&1 \
  || { tail -20 build/keyboard-checks-build.log; exit 1; }

xcrun simctl boot "$SIM" 2>/dev/null || true
xcrun simctl bootstatus "$SIM" -b >/dev/null
# The keyboard list is only written when it differs, and the simulator restarted when it was: rewriting it
# on a running simulator leaves the system's keyboard hidden.
WANT='("en_US@sw=QWERTY;hw=Automatic", "emoji@sw=Emoji", "com.davidshi.literacy.keyboard")'
HAVE=$(xcrun simctl spawn "$SIM" defaults read .GlobalPreferences AppleKeyboards 2>/dev/null | tr -d '\n "' || true)
if [ "$HAVE" != "$(echo "$WANT" | tr -d ' "')" ]; then
  xcrun simctl spawn "$SIM" defaults write .GlobalPreferences AppleKeyboards -array \
    "en_US@sw=QWERTY;hw=Automatic" "emoji@sw=Emoji" "com.davidshi.literacy.keyboard"
  xcrun simctl shutdown "$SIM"
  xcrun simctl boot "$SIM"
  xcrun simctl bootstatus "$SIM" -b >/dev/null
fi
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
