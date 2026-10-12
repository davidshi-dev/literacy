#!/bin/sh
# Runs the quickstart checks a simulator can stand in for: sets the simulator to Chinese, reinstalls
# the app, runs UITests/DeviceChecksUITests (real screenshots of the system's own Chinese screens),
# then inspects the app's container for stored images (screenshots must never be stored).
#
#     tools/simulator_checks.sh ["iPhone 17 Pro"]
#
# Passing here marks a check "Sim" in a quickstart. A simulator has no Action button, translation
# packs, airplane mode or phone-speed timing, so those checks stay open until run on the phone.
set -eu
cd "$(dirname "$0")/.."
NAME="${1:-iPhone 17 Pro}"
BUNDLE=com.davidshi.literacy
SIM=$(xcrun simctl list devices available | grep -F "$NAME (" | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
[ -n "$SIM" ] || { echo "no simulator named $NAME" >&2; exit 2; }

xcrun simctl shutdown "$SIM" 2>/dev/null || true
xcrun simctl boot "$SIM"
xcrun simctl spawn "$SIM" defaults write -g AppleLanguages -array zh-Hans
xcrun simctl spawn "$SIM" defaults write -g AppleLocale -string zh_CN
xcrun simctl shutdown "$SIM"
xcrun simctl boot "$SIM"
xcrun simctl bootstatus "$SIM" -b >/dev/null
xcrun simctl uninstall "$SIM" "$BUNDLE" 2>/dev/null || true

xcodegen generate >/dev/null
rm -rf build/simulator-checks.xcresult
status=0
xcodebuild test -scheme Literacy -destination "platform=iOS Simulator,id=$SIM" -derivedDataPath build \
  -only-testing:LiteracyUITests/DeviceChecksUITests -resultBundlePath build/simulator-checks.xcresult \
  > build/simulator-checks.log 2>&1 || status=1
grep -E "Test Case .*(passed|failed)|error:" build/simulator-checks.log | sed -E "s/.*(Test Case|error:)/\1/" || true

# D12: after the captures above, the app may hold crops but no full screenshot.
data=$(xcrun simctl get_app_container "$SIM" "$BUNDLE" data)
tools/check_stored_images.py "$data" || status=1
# The shared container too (the list lives there, and the share extension reads into memory only): D18.
group=$(xcrun simctl get_app_container "$SIM" "$BUNDLE" groups 2>/dev/null | awk '/group.com.davidshi.literacy/ {print $2}')
if [ -n "$group" ]; then tools/check_stored_images.py "$group" || status=1; fi

# Telemetry written by those captures: events exist, a no-text screen was recorded as such, and no
# captured text (any Han character) is in any file.
telemetry="$data/Documents/Telemetry"
events=$(find "$telemetry" -name '*.event.json' 2>/dev/null | wc -l | tr -d ' ')
none=$(grep -l noLearnableText "$telemetry"/*.event.json 2>/dev/null | wc -l | tr -d ' ')
text=$(grep -lP '[\x{4e00}-\x{9fff}]' "$telemetry"/*.json 2>/dev/null | wc -l | tr -d ' ')
if [ "$events" -gt 0 ] && [ "$none" -gt 0 ] && [ "$text" -eq 0 ]; then
  echo "Telemetry passed: $events events, $none for a screen with no text, no captured text stored"
else
  echo "Telemetry failed: $events events, $none no-text events, $text files with captured text"; status=1
fi
exit $status
