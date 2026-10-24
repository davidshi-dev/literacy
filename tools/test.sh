#!/bin/sh
# One entry point for every automated check. Nothing here needs the phone (docs/testing.md).
#
#     tools/test.sh [unit|keyboard|sim|server|all] [UITestClass[/testName]]
#
#   unit      LiteracyKit's tests (swift test), a few seconds
#   keyboard  the keyboard's flows in the app's test host on the simulator
#   sim       the capture, viewing, list, speech and language flows on the simulator, then the stored-image scan
#             (viewing: app, group and share extension containers) and the telemetry scan
#   server    the Worker's tests (vitest in Miniflare), no simulator and no network
#   all       unit, then every simulator group at once, then server (the default)
#
# Everything runs on iOS 27. The keyboard classes run on "iPhone 17 iOS27" and every other group on the first free
# of "iPhone 17 iOS27 2" … "iPhone 17 iOS27 $SIM_POOL" (SIM_NAME changes the base name); each is created on first
# use on the iOS 27 runtime. The keyboard simulator's setup (uninstall, install,
# enable the keyboard, restart: the order that makes iOS offer it) is redone only when the built app changed.
# Several worktrees can run this at once: a simulator is leased for the length of a group, so two runs never
# share one (SIM_POOL is how many numbered simulators exist, the keyboard's plain-named one aside). At most SIM_MAX
# (default 3) are leased at once across all runs; a group beyond that waits for a free lease.
# A UI test that passed is not run again on the same code: see "Passed-test cache" below (TEST_FORCE=1 runs everything).
# Failed flows leave a screenshot and the element tree in /tmp/literacy-keyboard-shots.
set -eu
cd "$(dirname "$0")/.."
mkdir -p build
WHAT="${1:-all}"
ONLY="${2:-}"
NAME="${SIM_NAME:-iPhone 17 iOS27}"
BUNDLE=com.davidshi.literacy
status=0
START=$(date +%s)
elapsed() { echo $(( $(date +%s) - START )); }

# Nothing here waits forever or runs past 30 minutes (CLAUDE.md "Bounded runs").
( sleep 1750; echo "tools/test.sh passed 30 minutes; stopping" >&2; pkill -TERM -P $$ 2>/dev/null; kill -TERM $$ 2>/dev/null ) &
WATCHDOG=$!
LOCKS=/tmp/literacy-sim-locks   # shared by every worktree: one directory per leased simulator, holding the owner's pid
POOL="${SIM_POOL:-7}"
MAX="${SIM_MAX:-3}"
mkdir -p "$LOCKS"
release_all() { for d in "$LOCKS"/lease-*; do [ "$(cat "$d/pid" 2>/dev/null)" = "$$" ] && rm -rf "$d"; done; return 0; }
# The watchdog's `sleep` is its child: stop it too, or it outlives the script holding the caller's output open.
trap 'pkill -P $WATCHDOG 2>/dev/null; kill $WATCHDOG 2>/dev/null; release_all' EXIT

# try_lease "SIMULATOR NAME": takes it unless another live run holds it or SIM_MAX leases (all worktrees, default 3:
# every simulator costs about a gigabyte) are already held; a dead owner's lease is taken over.
try_lease() {
  dir="$LOCKS/lease-$(echo "$1" | tr ' ' '_')"
  for d in "$LOCKS"/lease-*; do
    [ -d "$d" ] || continue
    o=$(cat "$d/pid" 2>/dev/null || true)
    [ -n "$o" ] && ! kill -0 "$o" 2>/dev/null && rm -rf "$d"
  done
  if mkdir "$dir" 2>/dev/null; then
    echo $$ > "$dir/pid"
    if [ "$(ls -d "$LOCKS"/lease-* 2>/dev/null | wc -l | tr -d ' ')" -gt "$MAX" ]; then
      rm -rf "$dir"; sleep $(( $$ % 3 ))   # over the cap: back off, with a pid-based delay so two runs don't retry in step
      return 1
    fi
    return 0
  fi
  return 1
}

# lease_wait [NAME]: that simulator, or (no argument) the first free numbered one. Waits at most 20 minutes.
lease_wait() {
  t=$(date +%s)
  while :; do
    if [ -n "${1:-}" ]; then
      try_lease "$1" && { echo "$1"; return 0; }
    else
      n=2
      while [ "$n" -le "$POOL" ]; do try_lease "$NAME $n" && { echo "$NAME $n"; return 0; }; n=$((n + 1)); done
    fi
    [ $(( $(date +%s) - t )) -ge 1200 ] && { echo "no free simulator after 20 minutes (see $LOCKS)" >&2; return 1; }
    sleep 2
  done
}

release() { rm -rf "$LOCKS/lease-$(echo "$1" | tr ' ' '_')"; }

. tools/bounded.sh

server() {
  echo "== server"
  if (cd server && bounded 300 npm ci --no-audit --no-fund > ../build/server-tests.log 2>&1 && bounded 300 npm test >> ../build/server-tests.log 2>&1); then
    grep -E "Tests " build/server-tests.log | tail -1
    echo "server PASSED ($(elapsed) s)"
  else
    tail -15 build/server-tests.log
    echo "server FAILED (full log: build/server-tests.log)"; status=1
  fi
}

# Tests named `latency…` assert a wall-clock budget, so they run alone in a second pass: under the parallel run
# the same check takes several times longer and fails for load, not for a slowdown (docs/testing.md).
unit() {
  echo "== unit"
  ok=1
  (cd Packages/LiteracyKit && bounded 600 swift test --skip '/latency' > ../../build/unit-tests.log 2>&1) || ok=0
  (cd Packages/LiteracyKit && bounded 300 swift test --no-parallel --filter '/latency' > ../../build/unit-latency-tests.log 2>&1) || ok=0
  # The Tatoeba corpus is downloaded once into tools/.cache (rime_corpus.py, with its own time limit). Offline, the tests
  # that need it are skipped with the reason below; they are never counted as passed.
  bounded 150 python3 tools/rime_corpus.py > build/corpus.log 2>&1 || echo "corpus not available, its tests are skipped: $(cat build/corpus.log)"
  (cd tools && bounded 60 python3 -m unittest discover -v -s . -p 'test_*.py' > ../build/tools-tests.log 2>&1) || ok=0
  grep -E "skipped '" build/tools-tests.log | sed 's/^/SKIPPED: /' || true
  # A filter that matches nothing passes silently, so the serialized pass must have run something.
  grep -qE "Test run with [1-9][0-9]* tests? .*passed" build/unit-latency-tests.log || ok=0
  if [ "$ok" = 1 ]; then
    cat build/unit-tests.log build/unit-latency-tests.log | grep -E "Test run with" | sed -E 's/.*with ([0-9]+) tests.*/\1/' | paste -sd+ - | bc | sed 's/$/ tests/'
    echo "unit PASSED ($(elapsed) s)"
  else
    cat build/unit-tests.log build/unit-latency-tests.log | grep -E "error:|failed|Fatal" | grep -v "CoreData:" | tail -15
    echo "unit FAILED (full logs: build/unit-tests.log, build/unit-latency-tests.log)"; status=1
  fi
}

# The simulator called $1, created on first use.
simulator_id() {
  id=$(xcrun simctl list devices available | grep -F "$1 (" | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
  if [ -z "$id" ]; then
    runtime=$(xcrun simctl list runtimes available | grep -E "^iOS 27" | tail -1 | sed -E 's/.* - (com\.apple[^ ]*)$/\1/')
    id=$(xcrun simctl create "$1" com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro "$runtime")
    echo "created simulator $1 ($id)" >&2
  fi
  echo "$id"
}

# Enables the keyboard in simulator $1, which needs the app installed before a restart. English only: with a
# Chinese language set iOS adds Apple's own zh-Hans keyboard and ours is not offered. Skipped when the built
# app is the one the simulator was prepared with.
prepare() {
  app=build/Build/Products/Debug-iphonesimulator/Literacy.app
  stamp="$LOCKS/stamp-$1"
  now=$(find "$app" -type f -exec md5 -q {} + | sort | md5 -q)
  booted=$(xcrun simctl list devices | grep -F "$1" | grep -c Booted || true)
  if [ -f "$stamp" ] && [ "$(cat "$stamp")" = "$now" ] && [ "$booted" -gt 0 ]; then
    return
  fi
  xcrun simctl boot "$1" 2>/dev/null || true
  xcrun simctl bootstatus "$1" -b >/dev/null
  xcrun simctl uninstall "$1" "$BUNDLE" 2>/dev/null || true
  xcrun simctl install "$1" "$app"
  xcrun simctl spawn "$1" defaults write .GlobalPreferences AppleKeyboards -array \
    "en_US@sw=QWERTY;hw=Automatic" "emoji@sw=Emoji" "com.davidshi.literacy.keyboard"
  # iOS 27 offers the extension to the host only with this set.
  xcrun simctl spawn "$1" defaults write .GlobalPreferences AppleKeyboardsExpanded -bool true
  xcrun simctl spawn "$1" defaults write .GlobalPreferences AppleLanguages -array en-US
  xcrun simctl spawn "$1" defaults write .GlobalPreferences AppleLocale -string en_US
  xcrun simctl shutdown "$1"
  xcrun simctl boot "$1"
  xcrun simctl bootstatus "$1" -b >/dev/null
  pkill -f 'Literacy[K]eyboard' 2>/dev/null || true   # the old keyboard process otherwise keeps running stale code
  sleep 1
  echo "$now" > "$stamp"
}

# xcodebuild shuts a simulator down after a run; looking inside an install needs it booted.
boot() {
  xcrun simctl boot "$1" 2>/dev/null || true
  xcrun simctl bootstatus "$1" -b >/dev/null
}

# The capture flows start from an empty list and no telemetry; the install itself is kept.
wipe_data() {
  boot "$1"
  xcrun simctl terminate "$1" "$BUNDLE" 2>/dev/null || true
  for dir in $(xcrun simctl get_app_container "$1" "$BUNDLE" groups 2>/dev/null | cut -f2 || true); do
    find "$dir" -name 'Vocabulary.store*' -delete 2>/dev/null || true
  done
  data=$(xcrun simctl get_app_container "$1" "$BUNDLE" data 2>/dev/null || true)
  [ -n "$data" ] && rm -rf "$data/Documents/Telemetry" "$data/Documents/UITestServer" "$data/Documents/Feedback"
  return 0
}

# The keyboard ranks what the user chose before first, and keeps that between runs; every run starts without it.
forget_learned_choices() {
  boot "$1"
  pkill -f 'Literacy[K]eyboard' 2>/dev/null || true   # the engine is opened once per process
  for dir in $(xcrun simctl get_app_container "$1" "$BUNDLE" groups 2>/dev/null | cut -f2 || true); do
    rm -rf "$dir/rime/user"
  done
}

# No full screenshot or photo is stored: scans the app's data container, the app group's (which holds the store the
# share extension writes to) and every share extension data container, when it has run. It fails when it finds no
# stored image at all, so a scan of an empty store cannot pass. scan_images SIMULATOR [extension-required]: with
# the second argument it also fails when no extension container exists, since the class shared through the
# extension and the images in that container would otherwise go unscanned.
scan_images() {
  boot "$1"
  data=$(xcrun simctl get_app_container "$1" "$BUNDLE" data) || { echo "the app's container was not found"; return 1; }
  groups=$(xcrun simctl get_app_container "$1" "$BUNDLE" groups 2>/dev/null | cut -f2 || true)
  # simctl cannot resolve an extension's bundle id, so find its containers by the identifier in their metadata.
  extension=""
  for meta in "$HOME/Library/Developer/CoreSimulator/Devices/$1/data/Containers/Data/PluginKitPlugin"/*/.com.apple.mobile_container_manager.metadata.plist; do
    [ -f "$meta" ] || continue
    [ "$(/usr/libexec/PlistBuddy -c "Print :MCMMetadataIdentifier" "$meta" 2>/dev/null)" = "$BUNDLE.share" ] && extension="$extension $(dirname "$meta")"
  done
  if [ -z "$extension" ]; then
    if [ -n "${2:-}" ]; then echo "FAILED: the share extension has no container on this simulator, so what it stored was not scanned"; return 1; fi
    echo "note: the share extension has no container on this simulator (it never ran)"
  fi
  # shellcheck disable=SC2086
  tools/check_stored_images.py "$data" $groups $extension
}

# After the capture flows: no full screenshot is stored, and no captured text is in telemetry.
scan_container() {
  bad=0
  scan_images "$1" || bad=1
  data=$(xcrun simctl get_app_container "$1" "$BUNDLE" data)
  telemetry="$data/Documents/Telemetry"
  events=$(find "$telemetry" -name '*.event.json' 2>/dev/null | wc -l | tr -d ' ')
  none=$(grep -l noLearnableText "$telemetry"/*.event.json 2>/dev/null | wc -l | tr -d ' ')
  text=$(grep -lP '[\x{4e00}-\x{9fff}]' "$telemetry"/*.json 2>/dev/null | wc -l | tr -d ' ')
  if [ "$events" -gt 0 ] && [ "$none" -gt 0 ] && [ "$text" -eq 0 ]; then
    echo "telemetry PASSED: $events events, $none for a screen with no text, no captured text stored"
  else
    echo "telemetry FAILED: $events events, $none no-text events, $text files with captured text"; bad=1
  fi
  return $bad
}

# Passed-test cache. A UI test that passed is recorded under a hash of everything it is built from (App, Keyboard, Share,
# Packages, UITests, project.yml, Config except the install key Config/Server.xcconfig, which only some checkouts have; this script), taken from the working tree so uncommitted edits count. Any
# worktree with the same files shares the record. A later sim/keyboard run skips those tests; a failed test is never
# recorded, so it runs again. TEST_FORCE=1 ignores the record. Records older than a week are deleted.
CACHE_ROOT=/tmp/literacy-test-cache
build_hash() {
  find App Keyboard Share Packages UITests Config project.yml tools/test.sh -type f \
    ! -path '*/.build/*' ! -path '*/.swiftpm/*' ! -name .DS_Store ! -path Config/Server.xcconfig -print0 2>/dev/null | sort -z | xargs -0 shasum | shasum | cut -d' ' -f1
}
# every test in the classes of $1 as Class/test; an item that already names a test is kept as it is
expand_tests() {
  for c in $1; do
    case "$c" in
      */*) echo "$c" ;;
      *) awk -v want="$c" '/^[ \t]*(final )?class [A-Za-z0-9_]+/ { for (i = 1; i <= NF; i++) if ($i == "class") { n = $(i + 1); sub(/[^A-Za-z0-9_].*/, "", n); cur = n } }
                          /func test[A-Za-z0-9_]*\(/ { if (cur == want) { t = $0; sub(/.*func /, "", t); sub(/\(.*/, "", t); print want "/" t } }' UITests/*.swift ;;
    esac
  done
}
is_cached() { [ -z "${TEST_FORCE:-}" ] && [ -e "$CACHE_DIR/$(echo "$1" | tr / .)" ]; }
# the tests of $1 that have no record
pending_tests() { for t in $(expand_tests "$1"); do is_cached "$t" || echo "$t"; done; }
# records every test the log $1 shows as passed
record_passed() {
  grep -E "Test Case .* passed" "$1" | sed -E "s/.*Test Case '-\[LiteracyUITests\.(.*) (.*)\]' passed.*/\1.\2/" | while read -r t; do : > "$CACHE_DIR/$t"; done
}

# One group of UI test classes on its own simulator: group TAG "SIMULATOR NAME" "Class Class ...". A SIMULATOR
# NAME of "pool" takes whichever numbered simulator is free. Writes build/group-TAG.status (0 or 1); every line it
# prints starts with [TAG].
group() {
  tag=$1; want=$2; classes=$3; scan_ok=""
  names=$(echo "$classes" | sed 's#/[^ ]*##g')   # "Class/test" -> "Class"
  # A group with whole-run scans (stored images, telemetry) records its tests only when it ran in full and the scans
  # passed, so it skips nothing unless the whole group is recorded; any other group records and skips per test.
  scan=""
  case " $names " in *" CaptureFlowsUITests "*) scan=container ;; *" ViewingFlowsUITests "*) scan=images ;; esac
  skips=""
  if [ -z "$scan" ]; then
    for t in $(expand_tests "$classes"); do is_cached "$t" && skips="$skips -skip-testing:LiteracyUITests/$t"; done
  fi
  if [ -z "$(pending_tests "$classes")" ]; then
    echo "[$tag] skipped, all passed on this code already: $classes"; echo 0 > "build/group-$tag.status"; return 0
  fi
  if [ "$want" = pool ]; then simname=$(lease_wait) || simname=""; else simname=$(lease_wait "$want") || simname=""; fi
  if [ -z "$simname" ]; then echo "[$tag] FAILED: no simulator"; echo 1 > "build/group-$tag.status"; return 0; fi
  sim=$(simulator_id "$simname")
  # Only the keyboard needs the setup dance, and it is only reliable on the original simulator, not a clone
  # or a new one (a keyboard that is listed there often never appears).
  case " $names " in *" KeyboardFlowsUITests "*|*" KeyboardTouchUITests "*) prepare "$sim"; forget_learned_choices "$sim" ;; esac
  case " $names " in *" CaptureFlowsUITests "*|*" CaptureBehaviourFlowsUITests "*|*" CaptureCardFlowsUITests "*|*" CaptureScaleFlowsUITests "*|*" DeliveryFlowsUITests "*|*" PracticeFlowsUITests "*|*" ViewingFlowsUITests "*) wipe_data "$sim" ;; esac
  only=""
  for t in $classes; do only="$only -only-testing:LiteracyUITests/$t"; done
  for t in $skips; do echo "[$tag] skipped (passed on this code already): ${t#-skip-testing:LiteracyUITests/}"; done
  log=build/ui-$tag.log
  : > "$log"
  # A run never hangs: XCTest cuts a test off after 90 s, this loop the whole group after the deadline, and
  # xcodebuild is stopped 15 s after it prints its last line.
  deadline=600   # a group never runs past 10 minutes; the script as a whole never past 30
  case "$ONLY" in */*) deadline=300 ;; esac
  rm -rf "build/ui-$tag.xcresult"
  # shellcheck disable=SC2086
  xcodebuild test-without-building -scheme Literacy -destination "platform=iOS Simulator,id=$sim" -derivedDataPath build \
    $only $skips -resultBundlePath "build/ui-$tag.xcresult" \
    -test-timeouts-enabled YES -default-test-execution-time-allowance 60 -maximum-test-execution-time-allowance 240 \
    > "$log" 2>&1 &
  pid=$!
  t0=$(date +%s); seen=0; done_at=0; ok=0
  while kill -0 "$pid" 2>/dev/null; do
    sleep 1
    grep -E "Test Case .*(passed|failed)" "$log" \
      | sed -E "s/.*Test Case '-\[LiteracyUITests\.(.*) (.*)\]' (passed|failed) \((.*) seconds\)\./[$tag]  \3  \1.\2 (\4 s)/" \
      | sed -n "$((seen + 1)),\$p" > "build/.new-$tag"
    seen=$((seen + $(wc -l < "build/.new-$tag"))); cat "build/.new-$tag"
    now=$(date +%s)
    if grep -qE "Test Suite '(Selected tests|All tests)' (passed|failed)" "$log"; then
      [ "$done_at" -eq 0 ] && done_at=$now
      if [ $((now - done_at)) -ge 15 ]; then
        echo "[$tag] xcodebuild did not exit after the tests finished; stopping it"
        pkill -TERM -P "$pid" 2>/dev/null; kill -TERM "$pid" 2>/dev/null; break
      fi
    fi
    if [ $((now - t0)) -ge "$deadline" ]; then
      echo "[$tag] TIMED OUT after ${deadline}s; stopping xcodebuild" >&2
      pkill -TERM -P "$pid" 2>/dev/null; kill -TERM "$pid" 2>/dev/null; sleep 3; kill -KILL "$pid" 2>/dev/null
      break
    fi
  done
  wait "$pid" 2>/dev/null || true
  grep -qE "Test Suite '(Selected tests|All tests)' passed" "$log" && ! grep -qE "Test Case .* failed" "$log" && ok=1
  grep -E "error:" "$log" | sed -E "s/.*error: /[$tag] /" | sort -u | cut -c1-300 || true
  rc=$((1 - ok))
  if [ -n "$scan" ]; then
    case "$classes" in
      */*) echo "[$tag] stored-image and telemetry scans skipped and nothing recorded: tests were picked by name; they are recorded when the group runs in full" ;;
      *) if [ "$scan" = container ]; then
           scan_container "$sim" > "build/scan-$tag.txt" 2>&1 || rc=1
         else
           scan_images "$sim" extension > "build/scan-$tag.txt" 2>&1 || rc=1
         fi
         sed "s/^/[$tag] /" "build/scan-$tag.txt"
         [ "$rc" -eq 0 ] && scan_ok=1 ;;
    esac
  fi
  # The last word: a failed test in the log fails the group, whatever else ran or reset rc above.
  if grep -qE "Test Case .* failed|Test Suite '(Selected tests|All tests)' failed" "$log"; then rc=1; fi
  # Record last: a scan or a test that failed leaves nothing, so a re-run runs it all again.
  if [ -z "$scan" ] || [ -n "${scan_ok:-}" ]; then record_passed "$log"; fi
  echo "$rc" > "build/group-$tag.status"
  release "$simname"
  echo "[$tag] $([ "$rc" -eq 0 ] && echo PASSED || echo FAILED) ($(( $(date +%s) - t0 )) s)"
}

# Stops before any test when a simulator build (the app or an extension) carries the install key or a live server URL.
# Never prints the key.
check_no_server_identity() {
  for plist in build/Build/Products/Debug-iphonesimulator/Literacy.app/Info.plist \
               build/Build/Products/Debug-iphonesimulator/Literacy.app/PlugIns/*/Info.plist; do
    [ -f "$plist" ] || continue
    key=$(/usr/libexec/PlistBuddy -c "Print :LiteracyInstallKey" "$plist" 2>/dev/null || true)
    url=$(/usr/libexec/PlistBuddy -c "Print :LiteracyAPIURL" "$plist" 2>/dev/null || true)
    if [ -n "$key" ]; then
      echo "REFUSING TO TEST: $plist carries a non-empty LiteracyInstallKey (value not shown). A simulator build must not hold the real server identity." >&2
      return 1
    fi
    case "$url" in *workers.dev*)
      echo "REFUSING TO TEST: $plist points at the live server ($url). A simulator build must not." >&2
      return 1 ;;
    esac
  done
}

# Builds once, then runs the groups at the same time, each on its own simulator.
ui() {
  echo "== simulator"
  KB="KeyboardFlowsUITests KeyboardTouchUITests"
  case "$WHAT" in
    keyboard) requested="$KB" ;;
    sim)      requested="CaptureFlowsUITests LanguagesUITests CaptureBehaviourFlowsUITests CaptureCardFlowsUITests DeliveryFlowsUITests PracticeFlowsUITests ViewingFlowsUITests CaptureScaleFlowsUITests" ;;
    *)        requested="$KB LanguagesUITests CaptureFlowsUITests CaptureBehaviourFlowsUITests CaptureCardFlowsUITests DeliveryFlowsUITests PracticeFlowsUITests ViewingFlowsUITests CaptureScaleFlowsUITests" ;;
  esac
  [ -n "$ONLY" ] && requested="$ONLY"
  mkdir -p "$CACHE_ROOT"
  find "$CACHE_ROOT" -mindepth 1 -maxdepth 1 -type d -mtime +7 -exec rm -rf {} + 2>/dev/null || true
  CACHE_DIR="$CACHE_ROOT/$(build_hash)"
  mkdir -p "$CACHE_DIR"
  if [ -z "$(pending_tests "$requested")" ]; then
    echo "every requested test already passed on this code ($CACHE_DIR); nothing built or run. TEST_FORCE=1 runs them again."
    echo "simulator PASSED (cached, $(elapsed) s)"; return
  fi
  xcodegen generate >/dev/null
  bounded 600 xcodebuild build-for-testing -scheme Literacy -destination "generic/platform=iOS Simulator" -derivedDataPath build \
    -only-testing:LiteracyUITests > build/test-build.log 2>&1 || { grep -E "error:" build/test-build.log | sort -u | head -10; status=1; return; }
  check_no_server_identity || { status=1; return; }
  rm -f build/group-*.status
  rm -rf /tmp/literacy-keyboard-shots
  # Groups are waited for by pid: a bare `wait` would also wait for the 30-minute watchdog above.
  PIDS=""; EXPECT=""
  start() { EXPECT="$EXPECT $2"; "$@" & PIDS="$PIDS $!"; }
  if [ -n "$ONLY" ]; then
    case "$ONLY" in Keyboard*) EXPECT=one; group one "$NAME" "$ONLY" ;; *) EXPECT=one; group one pool "$ONLY" ;; esac
  else
    # An explicit class/test: one group. Otherwise the groups below, longest first. The shared launch of the
    # keyboard flows is per simulator, so keyboard classes can't share one.
    case "$WHAT" in
      keyboard) EXPECT=keyboard; group keyboard "$NAME" "$KB" ;;
      sim)      start group capture pool "CaptureFlowsUITests LanguagesUITests"
                start group behaviour pool "CaptureBehaviourFlowsUITests CaptureCardFlowsUITests DeliveryFlowsUITests"
                start group practice pool "PracticeFlowsUITests"
                start group viewing pool "ViewingFlowsUITests"
                wait $PIDS
                # Timings are read with nothing else running; the class also seeds 10,000 words.
                EXPECT="$EXPECT scale"; group scale pool "CaptureScaleFlowsUITests" ;;
      *)        start group keyboard "$NAME" "KeyboardFlowsUITests KeyboardTouchUITests LanguagesUITests"
                start group capture pool "CaptureFlowsUITests"
                start group behaviour pool "CaptureBehaviourFlowsUITests CaptureCardFlowsUITests DeliveryFlowsUITests"
                start group practice pool "PracticeFlowsUITests"
                start group viewing pool "ViewingFlowsUITests"
                wait $PIDS
                EXPECT="$EXPECT scale"; group scale pool "CaptureScaleFlowsUITests" ;;
    esac
  fi
  for tag in $EXPECT; do
    [ -e "build/group-$tag.status" ] || { echo "[$tag] never finished"; status=1; }
  done
  ran=0
  for f in build/group-*.status; do
    [ -e "$f" ] || continue
    ran=1
    [ "$(cat "$f")" = 0 ] || status=1
  done
  [ "$ran" -eq 1 ] || status=1
  echo "simulator $([ $status -eq 0 ] && echo PASSED || echo FAILED) ($(elapsed) s)"
}

case "$WHAT" in
  unit) unit ;;
  server) server ;;
  keyboard|sim) ui ;;
  all) unit; ui; server ;;
  *) echo "usage: tools/test.sh [unit|keyboard|sim|server|all] [UITestClass[/testName]]" >&2; exit 2 ;;
esac
echo "$([ $status -eq 0 ] && echo ALL PASSED || echo FAILED) in $(elapsed) s"
exit $status
