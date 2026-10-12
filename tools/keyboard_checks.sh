#!/bin/sh
# Runs the keyboard's flows on the simulator (UITests/KeyboardFlowsUITests): typing, choosing, long
# press, the list, hold space and search, inside the app's own test host (docs/keyboard-testing.md). Enables the keyboard, reinstalls the app, kills the old keyboard
# process (the simulator keeps running stale code otherwise) and keeps a screenshot of the main steps.
#
#     tools/keyboard_checks.sh ["iPhone 17"] [TestName]
#
# It uses its own simulator, created on first use, so a simulator in a odd keyboard state (or the one you
# work in) is never in the way. Screenshots: /tmp/literacy-keyboard-shots. A simulator has no translation packs, so the translated
# meaning of a phrase and phone-speed typing feel stay phone checks.
set -eu
cd "$(dirname "$0")/.."
NAME="${1:-iPhone 17}"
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
# Every run: uninstall, install, enable the keyboard, restart the simulator. That is the order that makes iOS
# offer the keyboard (it only does after it has seen the app at boot, and an install over the old one does not
# register the extension again), and the restart also ends the old keyboard process. English only: with a
# Chinese language set, iOS adds Apple's own zh-Hans keyboard and ours is not offered. iOS 27 also needs
# AppleKeyboardsExpanded, or it never offers the extension to the host.
xcrun simctl uninstall "$SIM" "$BUNDLE" 2>/dev/null || true
xcrun simctl install "$SIM" build/Build/Products/Debug-iphonesimulator/Literacy.app
xcrun simctl spawn "$SIM" defaults write .GlobalPreferences AppleKeyboards -array \
  "en_US@sw=QWERTY;hw=Automatic" "emoji@sw=Emoji" "com.davidshi.literacy.keyboard"
xcrun simctl spawn "$SIM" defaults write .GlobalPreferences AppleKeyboardsExpanded -bool true
xcrun simctl spawn "$SIM" defaults write .GlobalPreferences AppleLanguages -array en-US
xcrun simctl spawn "$SIM" defaults write .GlobalPreferences AppleLocale -string en_US
xcrun simctl shutdown "$SIM"
xcrun simctl boot "$SIM"
xcrun simctl bootstatus "$SIM" -b >/dev/null
# The simulator keeps running the old keyboard process after a reinstall.
pkill -f 'Literacy[K]eyboard' 2>/dev/null || true
sleep 2
rm -rf /tmp/literacy-keyboard-shots build/keyboard-checks.xcresult

TARGET=LiteracyUITests/KeyboardFlowsUITests${ONLY:+/$ONLY}
# A run never hangs: each test is cut off by XCTest after 45 s (60 s at most), the whole run by this deadline
# (a single test gets 150 s, all of them 600 s), and xcodebuild is stopped 15 s after it prints its last line.
DEADLINE=$([ -n "$ONLY" ] && echo 150 || echo 600)
LOG=build/keyboard-checks.log
: > "$LOG"
xcodebuild test-without-building -scheme Literacy -destination "platform=iOS Simulator,id=$SIM" -derivedDataPath build \
  -only-testing:"$TARGET" -resultBundlePath build/keyboard-checks.xcresult \
  -test-timeouts-enabled YES -default-test-execution-time-allowance 45 -maximum-test-execution-time-allowance 60 \
  > "$LOG" 2>&1 &
PID=$!
START=$(date +%s)
SEEN=0
DONE_AT=0
status=0
while kill -0 "$PID" 2>/dev/null; do
  sleep 2
  # progress, as it happens
  grep -E "Test Case .*(passed|failed)" "$LOG" | sed -E "s/.*Test Case '-\[LiteracyUITests\.KeyboardFlowsUITests (.*)\]' (passed|failed) \((.*) seconds\)\./  \2  \1 (\3 s)/" \
    | sed -n "$((SEEN + 1)),\$p" | tee /tmp/literacy-keyboard-new.txt
  SEEN=$((SEEN + $(wc -l < /tmp/literacy-keyboard-new.txt)))
  NOW=$(date +%s)
  if grep -q "Test Suite 'Selected tests' \(passed\|failed\)" "$LOG"; then
    [ "$DONE_AT" -eq 0 ] && DONE_AT=$NOW
    if [ $((NOW - DONE_AT)) -ge 15 ]; then
      echo "xcodebuild did not exit after the tests finished; stopping it"
      pkill -TERM -P "$PID" 2>/dev/null; kill -TERM "$PID" 2>/dev/null; break
    fi
  fi
  if [ $((NOW - START)) -ge "$DEADLINE" ]; then
    echo "TIMED OUT after ${DEADLINE}s; stopping xcodebuild" >&2
    pkill -TERM -P "$PID" 2>/dev/null; kill -TERM "$PID" 2>/dev/null; sleep 3; kill -KILL "$PID" 2>/dev/null
    status=1; break
  fi
done
wait "$PID" 2>/dev/null || true
grep -q "Test Suite 'Selected tests' passed" "$LOG" || status=1
grep -E "error:" "$LOG" | sed -E "s/.*error: //" | sort -u | cut -c1-300 || true
echo "$([ $status -eq 0 ] && echo PASSED || echo FAILED) in $(( $(date +%s) - START )) s. screenshots: /tmp/literacy-keyboard-shots"
exit $status
