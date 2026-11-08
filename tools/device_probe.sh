#!/usr/bin/env bash
# Runs an on-device UI test against the owner's phone and reports what it left, with no manual steps: the phone-only
# bug procedure in CLAUDE.md. Installs on the owner's phone, so run it only with the owner's yes.
# Takes a plain-name label only. The app ignores the flags that reset data off a simulator (UITestProfile).
# Refuses when the phone is disconnected or locked, when this checkout is behind main (the store holds the owner's
# data), or when the build fails. Prints the build tags the app or keyboard logged during the run: a run that shows
# an old tag ran stale code and says nothing. Each xcodebuild step stops after 12 minutes.
#
#   tools/device_probe.sh <label> <UITestClass[/testName]> [App Group log path, default Library/Diagnostics.log]
set -eo pipefail
cd "$(dirname "$0")/.."
. tools/bounded.sh
DEV=${DEVICE_ID:-00008160-001C74E20A00000A}
LABEL=${1:?label}; ONLY=LiteracyUITests/${2:?UI test class}; LOG=${3:-Library/Diagnostics.log}
[[ $LABEL =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ && $LABEL != *..* ]] \
  || { echo "The label must be a plain name (letters, digits, . _ -): it names a directory that is deleted." >&2; exit 1; }
OUT=build/device-probe/$LABEL
rm -rf "$OUT" "$OUT.xcresult"; mkdir -p "$OUT"

xcrun devicectl list devices 2>&1 | grep "$DEV" | grep -v unavailable | grep -qE "available|connected" \
  || { echo "The phone isn't connected: plug it in and unlock it." >&2; exit 1; }
xcrun devicectl device info lockState --device "$DEV" --timeout 20 2>&1 | grep -q "passcodeRequired: false" \
  || { echo "The phone is locked: unlock it." >&2; exit 1; }
git merge-base --is-ancestor main HEAD \
  || { echo "This checkout is behind main: merge main first (the phone's store is the owner's)." >&2; exit 1; }

bounded 720 xcodebuild build-for-testing -scheme Literacy -destination "id=$DEV" -derivedDataPath build/device \
  -allowProvisioningUpdates CURRENT_PROJECT_VERSION=2 > "$OUT/build.log" 2>&1 \
  || { grep -E "error:" "$OUT/build.log" | head; echo "The build failed: nothing installed." >&2; exit 1; }
xcrun devicectl device install app --device "$DEV" --timeout 120 --quiet build/device/Build/Products/Debug-iphoneos/Literacy.app
START=$(date -u +%H:%M:%S)
bounded 720 xcodebuild test-without-building -collect-test-diagnostics never -scheme Literacy -destination "id=$DEV" -derivedDataPath build/device \
  -only-testing:"$ONLY" -resultBundlePath "$OUT.xcresult" > "$OUT/test.log" 2>&1 || true
# "Critical process ... crashed" is iOS killing the keyboard with a host the test quit, not a crash.
grep -E "Test Case .*(passed|failed)|error:" "$OUT/test.log" | grep -v "Critical process" | tail -8 || true
xcrun xcresulttool export attachments --path "$OUT.xcresult" --output-path "$OUT" > /dev/null 2>&1 \
  && echo "attachments (manifest.json names them): $OUT" || echo "no attachments"
if xcrun devicectl device copy from --device "$DEV" --domain-type appGroupDataContainer \
     --domain-identifier group.com.davidshi.literacy --source "$LOG" --destination "$OUT/device.log" --quiet --timeout 30; then
  echo "build tags logged during the run: $(awk -v s="$START" '$1 >= s' "$OUT/device.log" | grep -oE 'build=[^ ]+' | sort | uniq -c | tr '\n' ' ')"
else
  echo "no device log at $LOG"
fi
