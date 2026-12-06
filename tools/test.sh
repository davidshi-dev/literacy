#!/bin/sh
# One entry point for every automated check. Nothing here needs the phone (docs/testing.md).
#
#     tools/test.sh [unit|keyboard|sim|server|all] [UITestClass[/testName]]
#     tools/test.sh sim stall     the stall check alone (below)
#
#   unit      LiteracyKit's tests (swift test), a few seconds
#   keyboard  the keyboard's flows in the app's test host on the simulator
#   sim       the capture, viewing, list, speech and language flows on the simulator, then the stored-image scan
#             (viewing: app, group and share extension containers) and the telemetry scan, and, with the scale group,
#             the stall check (the app launched without XCUITest; "Stall check" below)
#   server    the Worker's tests (vitest in Miniflare), no simulator and no network
#   all       unit, server and every simulator class (unit and server beside the classes, once the build is done), the default
#
# All checks run on iOS 27 on three pool simulators "literacy sim 1" to "literacy sim 3" (SIM_NAME sets the base name).
# Each is a clone of "literacy sim base". The base is prepared once per fingerprint (plists, entitlements, iOS runtime,
# setup steps below). The keyboard and its Full Access are set through the real Settings app (UITests/SimSetupUITests).
# A pool simulator with another fingerprint is deleted and cloned again. None is prepared in place.
# A run leases a pool simulator for its use (machine-wide, /tmp/literacy-sim-locks), so no more than three are in use.
# A run waits for a free one. A simulator is shut down when its lease is released.
# Workers (one per leased simulator) take the UI classes from a queue, longest first. The first worker always starts; each
# further one starts only while the kernel's memory pressure is normal, and the newest stops taking classes when it is
# not ("Memory pressure" below).
# The scale group runs alone after them.
# Unit and server tests run beside the UI classes after the build. The latency-budget pass runs alone after them.
# A UI test that passed does not run again on the same code ("Passed-test cache" below). TEST_FORCE=1 runs all.
# A failed flow leaves a screenshot and the element tree in /tmp/literacy-keyboard-shots.
set -eu
cd "$(dirname "$0")/.."
mkdir -p build
# A mode takes one selector. The shell would drop the rest of `sim A B C`.
[ "$#" -le 2 ] || { echo "tools/test.sh takes one selector after the mode: pass several tests or classes as one quoted argument, e.g. tools/test.sh sim \"A B C\"" >&2; exit 2; }
WHAT="${1:-all}"
ONLY="${2:-}"
NAME="${SIM_NAME:-literacy sim}"
BUNDLE=com.davidshi.literacy
status=0
START=$(date +%s)
elapsed() { echo $(( $(date +%s) - START )); }

# Nothing here waits forever or runs past 30 minutes (CLAUDE.md "Bounded runs").
( sleep 1750; echo "tools/test.sh passed 30 minutes; stopping" >&2; pkill -TERM -P $$ 2>/dev/null; kill -TERM $$ 2>/dev/null ) &
WATCHDOG=$!
LOCKS=${SIM_LOCKS:-/tmp/literacy-sim-locks}   # shared by all worktrees: one directory per leased simulator, holding the owner's pid
SIMSTATE=${SIM_STATE:-/tmp/literacy-sim-state}   # the fingerprint of each simulator; the time each class took
POOL=3
mkdir -p "$LOCKS" "$SIMSTATE"
# Shut the simulator down before the lease is released, so no booted simulator is left behind or taken over.
release() {
  xcrun simctl shutdown "$(simulator_id "$1")" 2>/dev/null || true
  rm -rf "$LOCKS/lease-$(echo "$1" | tr ' ' '_')"
}
release_all() {
  for d in "$LOCKS"/lease-*; do
    [ "$(cat "$d/pid" 2>/dev/null)" = "$$" ] && release "$(basename "$d" | sed -e 's/^lease-//' -e 's/_/ /g')"
  done
  return 0
}
# The watchdog's `sleep` is its child. Stop the subshell first, then its sleep. (If the sleep dies first, the
# subshell goes on to "passed 30 minutes" and kills this script.) Keep the script's exit status: a failing
# command in this trap (set -e) once replaced ALL PASSED with exit 1.
stop_watchdog() {
  sw_sleep=$(pgrep -P "$WATCHDOG" 2>/dev/null || true)
  kill "$WATCHDOG" 2>/dev/null || true
  [ -z "$sw_sleep" ] || kill $sw_sleep 2>/dev/null || true
  { wait "$WATCHDOG"; } 2>/dev/null || true
}
trap 'ex_rc=$?; set +e; stop_watchdog; release_all; exit $ex_rc' EXIT

# A sim or keyboard run does not start beside another run that holds a lease: two runs exhaust memory and
# starve each other. SIM_SHARE=1 overrides this. The no-argument and `all` runs use several simulators themselves.
if [ -z "${SIM_SHARE:-}" ] && { [ "$WHAT" = sim ] || [ "$WHAT" = keyboard ]; }; then
  for d in "$LOCKS"/lease-*; do
    g_pid=$(cat "$d/pid" 2>/dev/null || true)
    [ -n "$g_pid" ] && [ "$g_pid" != "$$" ] && kill -0 "$g_pid" 2>/dev/null || continue
    g_cmd=$(ps -o command= -p "$g_pid" 2>/dev/null || true)
    case "$g_cmd" in *test.sh*) echo "another run holds a simulator: pid $g_pid ($g_cmd); wait for it, or SIM_SHARE=1 to run beside it" >&2; exit 1 ;; esac
  done
fi

# Taking a lease rewrites the owner's pid, so two workers must not do it at once: a short mutex.
# These functions run in several shells: each uses its own variable names.
lease_mutex() {
  lm=0
  while [ "$lm" -lt 100 ]; do
    lm_owner=$(cat "$LOCKS/mutex/pid" 2>/dev/null || true)
    [ -n "$lm_owner" ] && ! kill -0 "$lm_owner" 2>/dev/null && rm -rf "$LOCKS/mutex"
    if mkdir "$LOCKS/mutex" 2>/dev/null; then echo $$ > "$LOCKS/mutex/pid"; return 0; fi
    sleep 0.1; lm=$((lm + 1))
  done
  return 1
}

# try_lease "SIMULATOR NAME": takes it unless another live run holds it; a dead owner's lease is taken over.
try_lease() {
  lease_mutex || return 1
  tl_dir="$LOCKS/lease-$(echo "$1" | tr ' ' '_')"
  tl_owner=$(cat "$tl_dir/pid" 2>/dev/null || true)
  [ -n "$tl_owner" ] && ! kill -0 "$tl_owner" 2>/dev/null && rm -rf "$tl_dir"
  tl_rc=1
  if mkdir "$tl_dir" 2>/dev/null; then echo $$ > "$tl_dir/pid"; tl_rc=0; fi
  rm -rf "$LOCKS/mutex"
  return $tl_rc
}

# lease_wait: the first free pool simulator. Waits at most 20 minutes.
lease_wait() {
  lw_t=$(date +%s)
  while :; do
    lw_n=1
    while [ "$lw_n" -le "$POOL" ]; do
      try_lease "$NAME $lw_n" && { echo "$NAME $lw_n"; return 0; }
      lw_n=$((lw_n + 1))
    done
    [ $(( $(date +%s) - lw_t )) -ge 1200 ] && { echo "no free simulator after 20 minutes (see $LOCKS)" >&2; return 1; }
    sleep 2
  done
}

. tools/bounded.sh

# server and unit_main print nothing but their headline and return 0 or 1, so they can run beside the simulator groups.
server() {
  echo "== server"
  if (cd server && bounded 300 npm ci --no-audit --no-fund > ../build/server-tests.log 2>&1 && bounded 300 npm test >> ../build/server-tests.log 2>&1); then
    grep -E "Tests " build/server-tests.log | tail -1
    echo "server PASSED ($(elapsed) s)"
  else
    tail -15 build/server-tests.log
    echo "server FAILED (full log: build/server-tests.log)"; return 1
  fi
}

# Tests named `latency…` assert a wall-clock budget. They run alone in a second pass (unit_latency), because
# under the parallel run they take several times longer and fail for load (docs/testing.md).
unit_main() {
  echo "== unit"
  ok=0
  (cd Packages/LiteracyKit && bounded 600 swift test --skip '/latency' > ../../build/unit-tests.log 2>&1) || ok=1
  # The Tatoeba corpus in tools/.cache must be the export that tools/corpus.lock names (rime_corpus.py, docs/testing.md).
  # A stale corpus fails in every mode. A missing corpus (tools/.cache is never linked) or an OpenCC that cannot be
  # installed fails the full run. In `unit` it skips only the tests that need them, and the unit summary says so
  # (build/unit-corpus-skip.txt, printed by unit_latency).
  rm -f build/unit-corpus-skip.txt; optional=""
  corpus_rc=0; bounded 150 python3 tools/rime_corpus.py > build/corpus.log 2>&1 || corpus_rc=$?
  if { [ "$corpus_rc" = 3 ] || [ "$corpus_rc" = 4 ]; } && [ "$WHAT" = unit ]; then
    optional=1; echo "corpus fit and OpenCC tests SKIPPED, $(cat build/corpus.log)"
    echo "corpus fit and OpenCC tests SKIPPED: $(head -1 build/corpus.log) (docs/testing.md, \"The Tatoeba corpus is pinned\"); the full run checks them" > build/unit-corpus-skip.txt
  elif [ "$corpus_rc" != 0 ]; then echo "corpus check FAILED: $(cat build/corpus.log)"; ok=1; fi
  (cd tools && CORPUS_OPTIONAL=$optional bounded 270 python3 -m unittest discover -v -s . -p 'test_*.py' > ../build/tools-tests.log 2>&1) || ok=1
  return $ok
}

# The failing unit tests, one per line. A test is "known" if a bullet of docs/testing.md "Known failures on main" names it
# as `Suite.test`, else "new". Read from the logs of unit_main and unit_latency: swift-testing "✘ Test name() failed after"
# (also "✘ Test name(x:) with 3 test cases failed after") and unittest "FAIL: name (module.Class.name)" / "ERROR: ..."
list_failed_tests() {
  { grep -hE '^✘ Test [^ ]+ (with [0-9]+ test cases )?failed after' build/unit-tests.log build/unit-latency-tests.log 2>/dev/null | sed -E 's/^✘ Test ([^( ]+)\([^ ]*\) .*/\1/'
    grep -hE '^(FAIL|ERROR): ' build/tools-tests.log 2>/dev/null | sed -E 's/^(FAIL|ERROR): ([^ ]+) .*/\2/'
  } | sort -u | while read -r t; do
    if sed -n '/^## Known failures on main/,/^## /p' docs/testing.md | grep -E '^- ' | grep -oE '`[A-Za-z0-9_]+\.[A-Za-z0-9_]+(\(\))?`' | tr -d '`' | sed -E 's/.*\.//; s/\(\)$//' | grep -qxF "$t"
    then echo "failed (known): $t"; else echo "failed (new): $t"; fi
  done
}

# unit_latency MAIN_RC: the serialized pass, then the unit verdict (MAIN_RC is unit_main's).
unit_latency() {
  ok=$1
  (cd Packages/LiteracyKit && bounded 300 swift test --no-parallel --filter '/latency' > ../../build/unit-latency-tests.log 2>&1) || ok=1
  # A filter that matches nothing passes silently, so the serialized pass must run something.
  grep -qE "Test run with [1-9][0-9]* tests? .*passed" build/unit-latency-tests.log || ok=1
  if [ "$ok" = 0 ]; then
    cat build/unit-tests.log build/unit-latency-tests.log | grep -E "Test run with" | sed -E 's/.*with ([0-9]+) tests.*/\1/' | paste -sd+ - | bc | sed 's/$/ tests/'
    echo "unit PASSED ($(elapsed) s)"; cat build/unit-corpus-skip.txt 2>/dev/null || true
  else
    cat build/unit-tests.log build/unit-latency-tests.log | grep -E "error:|failed|Fatal" | grep -v "CoreData:" | tail -15
    list_failed_tests
    cat build/unit-corpus-skip.txt 2>/dev/null || true
    echo "unit FAILED (full logs: build/unit-tests.log, build/unit-latency-tests.log)"; return 1
  fi
}

# The id of the simulator called $1 ("" when there is none).
simulator_id() {
  xcrun simctl list devices available | grep -F "$1 (" | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/'
}

# What a base simulator is made from: the plists and entitlements it installs, the iOS runtime, the Settings drive and
# the setup steps. A pool simulator cloned from another fingerprint is stale.
fingerprint() {
  {
    xcrun simctl list runtimes available | grep -E "^iOS 27" | tail -1
    find App Keyboard Share AlarmWidget GateShield GateAction GateMonitor -type f \( -name '*.plist' -o -name '*.entitlements' \) -print0 | sort -z | xargs -0 shasum
    shasum UITests/SimSetupUITests.swift
    sed -n '/^# BASE-SETUP-BEGIN/,/^# BASE-SETUP-END/p' tools/test.sh
  } | shasum | cut -d' ' -f1
}

# Seconds to wait for xcodebuild to exit after its summary, and for the summary after the suite line (the tooling tests shorten both).
SUMMARY_GRACE=${SUMMARY_GRACE:-2}
SUMMARY_WAIT=${SUMMARY_WAIT:-30}

# rt_stop PID: end a run and its children. TERM, then KILL 3 s later if still alive, so the `wait` after it cannot hang.
rt_stop() {
  pkill -TERM -P "$1" 2>/dev/null || true; kill -TERM "$1" 2>/dev/null || true
  for _ in 1 2 3 4 5 6; do kill -0 "$1" 2>/dev/null || return 0; sleep 0.5; done
  pkill -KILL -P "$1" 2>/dev/null || true; kill -KILL "$1" 2>/dev/null || true
} 2>/dev/null   # the shell prints "Terminated: 15" for the reaped job; it is not a failure

SUMMARY_LINE="^\\*\\* TEST EXECUTE (SUCCEEDED|FAILED)"

# run_tests LOG DEADLINE TICK ARGS...: runs xcodebuild test-without-building ARGS in the background, logging to LOG.
# Every second it runs TICK (a function name, may be empty). The run ends at the first of these:
#  - xcodebuild exits;
#  - 2 s after xcodebuild prints "** TEST EXECUTE SUCCEEDED|FAILED **" (printed after the result bundle is written;
#    an earlier stop cuts the bundle and its failure screenshots);
#  - 30 s after the suite line, if the summary never comes (a stuck xcodebuild; the real summary follows in 10 to 16 s);
#  - DEADLINE seconds.
# The last two kill xcodebuild (timed_out=1 for the deadline).
run_tests() {
  rt_log=$1; rt_deadline=$2; rt_tick=$3; shift 3
  timed_out=0; : > "$rt_log"
  # -collect-test-diagnostics never: after a failure xcodebuild otherwise stages simctl_diagnostics (crash reports,
  # 178 MB after a day) and is silent for 30 s or more. The summary wait below then killed it with the result bundle
  # half written. Test attachments and screenshots are not part of those diagnostics.
  xcodebuild test-without-building -collect-test-diagnostics never "$@" > "$rt_log" 2>&1 &
  rt_pid=$!; rt_t0=$(date +%s); rt_suite=0; rt_summary=0; rt_stuck=0
  while kill -0 "$rt_pid" 2>/dev/null; do
    sleep 1
    [ -n "$rt_tick" ] && "$rt_tick"
    rt_now=$(date +%s)
    if [ "$rt_summary" -eq 0 ] && grep -qE "$SUMMARY_LINE" "$rt_log"; then rt_summary=$rt_now; fi
    if [ "$rt_suite" -eq 0 ] && grep -qE "^Test Suite '(Selected tests|All tests)' (passed|failed)" "$rt_log"; then rt_suite=$rt_now; fi
    if [ "$rt_summary" -ne 0 ] && [ $((rt_now - rt_summary)) -ge "$SUMMARY_GRACE" ]; then rt_stop "$rt_pid"; break; fi
    if [ "$rt_summary" -eq 0 ] && [ "$rt_suite" -ne 0 ] && [ $((rt_now - rt_suite)) -ge "$SUMMARY_WAIT" ]; then
      rt_stop "$rt_pid"; rt_stuck=1; break
    fi
    if [ $((rt_now - rt_t0)) -ge "$rt_deadline" ]; then timed_out=1; rt_stop "$rt_pid"; break; fi
  done
  { wait "$rt_pid"; } 2>/dev/null || true
  # Written after xcodebuild is gone: while it held the log open, its own writes would overwrite the note.
  [ "$rt_stuck" -eq 0 ] || echo "xcodebuild printed no summary $SUMMARY_WAIT s after the tests finished; stopped it" >> "$rt_log"
}

# run_passed LOG: whether the run in LOG passed, from xcodebuild's end-of-run summary. The suite line cannot say:
# after a test times out or crashes, XCTest relaunches and the suite line reports only the relaunch's totals.
run_passed() {
  grep -qE "^\*\* TEST EXECUTE SUCCEEDED" "$1" && ! grep -qE "^Failing tests:|Test Case .* failed" "$1"
}

# Base simulator. Made once per fingerprint under the preparation lock. Every pool simulator is a clone of it.
PREP="$SIMSTATE/prep.lock"
prep_lock() {
  pl_t=$(date +%s)
  while :; do
    pl_owner=$(cat "$PREP/pid" 2>/dev/null || true)
    [ -n "$pl_owner" ] && ! kill -0 "$pl_owner" 2>/dev/null && rm -rf "$PREP"
    if mkdir "$PREP" 2>/dev/null; then echo $$ > "$PREP/pid"; return 0; fi
    [ $(( $(date +%s) - pl_t )) -ge 900 ] && { echo "the base simulator is still being prepared by another run after 15 minutes" >&2; return 1; }
    sleep 2
  done
}
prep_unlock() { rm -rf "$PREP"; }

# make_base ID: ID is a new, shut-down simulator. English only: with a Chinese language, iOS adds Apple's zh-Hans
# keyboard and ours is not offered. iOS 27 offers a keyboard extension to the host only with AppleKeyboardsExpanded set.
# The keyboard and its Full Access go in through the real Settings app. The app must be installed first, and Settings
# keeps them in state that no simctl command writes.
# BASE-SETUP-BEGIN
make_base() {
  xcrun simctl boot "$1"
  xcrun simctl bootstatus "$1" -b >/dev/null
  xcrun simctl install "$1" build/Build/Products/Debug-iphonesimulator/Literacy.app
  xcrun simctl spawn "$1" defaults write .GlobalPreferences AppleKeyboardsExpanded -bool true
  xcrun simctl spawn "$1" defaults write .GlobalPreferences AppleLanguages -array en-US
  xcrun simctl spawn "$1" defaults write .GlobalPreferences AppleLocale -string en_US
  # Settings > Sounds > Keyboard Clicks off: the keyboard's playInputClick is the one sound a flow makes (docs/testing.md "Sound").
  xcrun simctl spawn "$1" defaults write com.apple.preferences.sounds keyboard-audio -bool false
  xcrun simctl shutdown "$1"
  xcrun simctl boot "$1"
  xcrun simctl bootstatus "$1" -b >/dev/null
  rm -rf build/sim-setup.xcresult
  run_tests build/sim-setup.log 240 "" -scheme Literacy -destination "platform=iOS Simulator,id=$1" -derivedDataPath build \
    -only-testing:LiteracyUITests/SimSetupUITests -resultBundlePath build/sim-setup.xcresult \
    -test-timeouts-enabled YES -default-test-execution-time-allowance 120 -maximum-test-execution-time-allowance 200
  xcrun simctl shutdown "$1"
  run_passed build/sim-setup.log
}
# BASE-SETUP-END

# ensure_base: the base simulator for fingerprint $FP, made if it is missing or was made for another one. Needs the lock.
ensure_base() {
  eb_name="$NAME base"
  eb_id=$(simulator_id "$eb_name")
  if [ -n "$eb_id" ] && [ "$(cat "$SIMSTATE/base.stamp" 2>/dev/null)" = "$FP" ]; then return 0; fi
  echo "preparing the base simulator \"$eb_name\" (once per fingerprint)" >&2
  rm -f "$SIMSTATE/base.stamp"
  if [ -n "$eb_id" ]; then xcrun simctl shutdown "$eb_id" 2>/dev/null || true; xcrun simctl delete "$eb_id"; fi
  eb_runtime=$(xcrun simctl list runtimes available | grep -E "^iOS 27" | tail -1 | sed -E 's/.* - (com\.apple[^ ]*)$/\1/')
  eb_id=$(xcrun simctl create "$eb_name" com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro "$eb_runtime")
  if make_base "$eb_id"; then
    echo "$FP" > "$SIMSTATE/base.stamp"
  else
    echo "the base simulator's setup failed (log: build/sim-setup.log)" >&2
    xcrun simctl delete "$eb_id" 2>/dev/null || true
    return 1
  fi
}

# prune_extras: deletes every simulator called "$NAME" or "$NAME N" beyond the pool of POOL (older runs made seven, and
# one plain-named for the keyboard), unless a live run holds its lease. Needs the preparation lock.
prune_extras() {
  xcrun simctl list devices available | sed -nE 's/^ +(.*) \(([0-9A-F-]{36})\) \(.*$/\2|\1/p' | while IFS='|' read -r pe_id pe_name; do
    pe_n=${pe_name#"$NAME"}
    [ "$pe_n" = "$pe_name" ] && continue
    case "$pe_n" in ""|" "[0-9]*) ;; *) continue ;; esac
    case "$pe_n" in " "[0-9]*) [ "${pe_n# }" -le "$POOL" ] && [ "${pe_n# }" -ge 1 ] && continue ;; esac
    pe_dir="$LOCKS/lease-$(echo "$pe_name" | tr ' ' '_')"
    pe_owner=$(cat "$pe_dir/pid" 2>/dev/null || true)
    [ -n "$pe_owner" ] && kill -0 "$pe_owner" 2>/dev/null && continue
    xcrun simctl shutdown "$pe_id" 2>/dev/null || true; xcrun simctl delete "$pe_id"
  done
}

# ensure_clone "NAME": makes the leased pool simulator NAME a clone of the current base. A clone of another fingerprint, or none, is deleted and cloned again.
ensure_clone() {
  ec_stamp="$SIMSTATE/stamp-$(echo "$1" | tr ' ' '_')"
  prep_lock || return 1
  ec_rc=0
  ensure_base || ec_rc=1
  prune_extras
  if [ "$ec_rc" = 0 ]; then
    ec_id=$(simulator_id "$1")
    if [ -z "$ec_id" ] || [ "$(cat "$ec_stamp" 2>/dev/null)" != "$FP" ]; then
      if [ -n "$ec_id" ]; then xcrun simctl shutdown "$ec_id" 2>/dev/null || true; xcrun simctl delete "$ec_id"; fi
      rm -f "$ec_stamp"
      xcrun simctl clone "$(simulator_id "$NAME base")" "$1" >/dev/null && echo "$FP" > "$ec_stamp" || ec_rc=1
    fi
  fi
  prep_unlock
  return $ec_rc
}

# xcodebuild shuts a simulator down after a run. Looking inside an install needs it booted.
boot() {
  bounded 60 xcrun simctl boot "$1" 2>/dev/null || true
  bounded 180 xcrun simctl bootstatus "$1" -b >/dev/null
}

# Every UI-test launch resets the app and moves the data the scans read (store, telemetry, reports) into
# Documents/UITestArchive/<launch number> (UITestProfile.resetAll). Every class run and the stall run start with that archive empty.
clear_archive() {
  boot "$1"
  data=$(xcrun simctl get_app_container "$1" "$BUNDLE" data 2>/dev/null || true)
  [ -n "$data" ] && rm -rf "$data/Documents/UITestArchive"
  return 0
}

# The keyboard ranks the user's earlier choices first and keeps them between runs. Every run starts without them.
forget_learned_choices() {
  boot "$1"
  pkill -f "Devices/$1/.*Literacy[K]eyboard" 2>/dev/null || true   # the engine opens once per process; keyboards on other simulators keep running
  for dir in $(xcrun simctl get_app_container "$1" "$BUNDLE" groups 2>/dev/null | cut -f2 || true); do
    rm -rf "$dir/rime/user"
  done
}

# No full screenshot or photo is stored. This scans the app's data container, the app group's (it holds the store the
# share extension writes to) and every share extension data container that exists. It fails when it finds no stored
# image at all, so a scan of an empty store cannot pass. scan_images SIMULATOR [extension-required]: with the second
# argument it also fails when no extension container exists. Without it, the images of a class that shared
# through the extension would go unscanned.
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

# Prints how many telemetry files under $1 hold Han text. Fails if the matcher errors (an error never reads as "none").
# The Mac's grep has no -P: match the UTF-8 bytes of U+4E00..U+9FFF (E4..E9, then two continuation bytes) in the C locale.
han_files() {
  han_re=$(printf '[\344-\351][\200-\277][\200-\277]')
  han_n=0
  for han_f in $(find "$1" -path '*/Telemetry/*' -name '*.json'); do
    LC_ALL=C grep -q "$han_re" "$han_f" && han_rc=0 || han_rc=$?
    if [ "$han_rc" -eq 0 ]; then han_n=$((han_n + 1)); elif [ "$han_rc" -ne 1 ]; then echo "grep failed ($han_rc) on a telemetry file" >&2; return 1; fi
  done
  echo "$han_n"
}

# After the capture flows: no full screenshot is stored, and no captured text is in telemetry.
scan_container() {
  bad=0
  scan_images "$1" || bad=1
  data=$(xcrun simctl get_app_container "$1" "$BUNDLE" data)
  # the live Telemetry folder and the one each launch's reset archived (UITestProfile.resetAll): every test's files
  events=$(find "$data/Documents" -path '*/Telemetry/*' -name '*.event.json' | wc -l | tr -d ' ')
  none=$(find "$data/Documents" -path '*/Telemetry/*' -name '*.event.json' -exec grep -l noLearnableText {} + | wc -l | tr -d ' ')
  text=$(han_files "$data/Documents") || { echo "telemetry FAILED: the scan for captured text could not run"; return 1; }
  if [ "$events" -gt 0 ] && [ "$none" -gt 0 ] && [ "$text" -eq 0 ]; then
    echo "telemetry PASSED: $events events, $none for a screen with no text, no captured text stored"
  else
    echo "telemetry FAILED: $events events, $none no-text events, $text files with captured text"; bad=1
  fi
  return $bad
}

# Passed-test cache. A UI test that passed is recorded under a hash of everything it is built from: App, Keyboard,
# Share, Packages, UITests, project.yml, Config (except Config/Server.xcconfig, the install key, which only some
# checkouts have) and this script. The hash comes from the working tree, so uncommitted edits count. Any worktree
# with the same files shares the record. A later sim/keyboard run skips those tests. A failed test is never recorded,
# so it runs again. TEST_FORCE=1 ignores the record. Records older than a week are deleted.
CACHE_ROOT=${TEST_CACHE:-/tmp/literacy-test-cache}
build_hash() {
  find App Keyboard Share AlarmWidget GateShield GateAction GateMonitor Packages UITests Config project.yml tools/test.sh -type f \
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
# the items of $1 that name no test: a class with no test in UITests, or Class/test that Class does not have
unknown_tests() {
  for ut in $1; do
    ut_class=${ut%%/*}
    case "$ut" in
      */*) expand_tests "$ut_class" | grep -qxF "$ut" || echo "$ut" ;;
      *) [ -n "$(expand_tests "$ut")" ] || echo "$ut" ;;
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

# Memory pressure. A booted simulator takes GBs; three on a 16 GB Mac can push it into swap and make timings fail. The
# kernel says when: `sysctl kern.memorystatus_vm_pressure_level` is 1 (normal), 2 (warn) or 4 (critical). (Free memory
# is no guide: macOS holds it near 30% by compressing.) The first worker always starts. A further one starts only while
# the level is normal, and only once the last one has its first test running, so the level shows that simulator's boot.
# When the level is not normal, the newest worker takes no more classes and its simulator shuts down when its class
# ends; a later class may start a new worker once the level is normal again. Waits are bounded (run_jobs).
pressure_level() { sysctl -n kern.memorystatus_vm_pressure_level 2>/dev/null || echo 1; }
pressure_name() { case "$1" in 1) echo normal ;; 2) echo warn ;; *) echo critical ;; esac; }
# mem_note TEXT: one event for the run's summary line
mem_note() { echo "$1" >> build/mem/events; }
# up_probe LOG UPFILE SIM: runs in the background; marks UPFILE once LOG shows a test started (or after 240 s).
up_probe() {
  up_n=0
  while [ "$up_n" -lt 240 ] && ! grep -qE "Test Case .* started" "$1" 2>/dev/null; do sleep 1; up_n=$((up_n + 1)); done
  [ -z "$2" ] || { echo "$3" > "$2.started"; : > "$2"; }
}

# One job: group TAG "SIMULATOR NAME" "Class Class ..." (a Class may be Class/test) on the leased simulator. Writes
# build/group-TAG.status (0 or 1); every line it prints starts with [TAG].
group() {
  tag=$1; simname=$2; classes=$3; scan_ok=""
  names=$(echo "$classes" | sed 's#/[^ ]*##g')   # "Class/test" -> "Class"
  # A group with whole-run scans (stored images, telemetry) records its tests only if it ran in full and the scans
  # passed. It skips nothing unless the whole group is recorded. Any other group records and skips per test.
  scan=$(scan_of "$names")
  skips=""
  if [ -z "$scan" ]; then
    for t in $(expand_tests "$classes"); do is_cached "$t" && skips="$skips -skip-testing:LiteracyUITests/$t"; done
  fi
  sim=$(simulator_id "$simname")
  # Forget the keyboard's learned choices, so a run starts as the first one did.
  case " $names " in *" KeyboardFlowsUITests "*|*" KeyboardTouchUITests "*) forget_learned_choices "$sim" ;; esac
  clear_archive "$sim"
  only=""
  for t in $classes; do only="$only -only-testing:LiteracyUITests/$t"; done
  for t in $skips; do echo "[$tag] skipped (passed on this code already): ${t#-skip-testing:LiteracyUITests/}"; done
  log=build/ui-$tag.log
  # A run never hangs. XCTest cuts a test off after 90 s. run_tests ends the whole job at the deadline (a job never
  # runs past 10 minutes, the script never past 30). xcodebuild stops 2 s after its end-of-run summary.
  deadline=600
  case "$classes" in */*) deadline=300 ;; esac
  rm -rf "build/ui-$tag.xcresult"
  seen=0
  progress() {
    grep -E "Test Case .*(passed|failed)" "$log" \
      | sed -E "s/.*Test Case '-\[LiteracyUITests\.(.*) (.*)\]' (passed|failed) \((.*) seconds\)\./[$tag]  \3  \1.\2 (\4 s)/" \
      | sed -n "$((seen + 1)),\$p" > "build/.new-$tag"
    seen=$((seen + $(wc -l < "build/.new-$tag"))); cat "build/.new-$tag"
  }
  t0=$(date +%s); ok=0
  up_probe "$log" "${MEM_UP_FILE:-}" "$sim" >/dev/null 2>&1 &
  probe=$!
  # shellcheck disable=SC2086
  run_tests "$log" "$deadline" progress -scheme Literacy -destination "platform=iOS Simulator,id=$sim" -derivedDataPath build \
    $only $skips -resultBundlePath "build/ui-$tag.xcresult" \
    -test-timeouts-enabled YES -default-test-execution-time-allowance 60 -maximum-test-execution-time-allowance 240
  progress
  kill "$probe" 2>/dev/null || true
  [ "$timed_out" = 1 ] && echo "[$tag] TIMED OUT after ${deadline}s; stopped xcodebuild" >&2
  run_passed "$log" && ok=1
  # A run that passed no test case passed nothing, whatever the suite line says.
  if ! grep -qE "Test Case .* passed" "$log"; then
    ok=0
    if grep -qE "Test Case .* failed" "$log"; then echo "[$tag] no test passed: a test failed"; else echo "[$tag] no test ran"; fi
  fi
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
  # Last word: a failed run fails the group, whatever else ran or reset rc above.
  run_passed "$log" || rc=1
  # Record last: a failed scan or test leaves no record, so a re-run runs all again.
  if [ -z "$scan" ] || [ -n "${scan_ok:-}" ]; then record_passed "$log"; fi
  # The time a whole class took orders the next run's queue (longest first).
  if [ "$rc" -eq 0 ] && [ -z "$skips" ]; then
    case "$classes" in */*|*" "*) ;; *) echo $(( $(date +%s) - t0 )) > "$SIMSTATE/seconds-$classes" ;; esac
  fi
  echo "$rc" > "build/group-$tag.status"
  echo "[$tag] $([ "$rc" -eq 0 ] && echo PASSED || echo FAILED) ($(( $(date +%s) - t0 )) s)"
}

# The whole-run scan a class set has: container (stored images and telemetry), images (stored images), or none.
scan_of() {
  case " $1 " in *" CaptureFlowsUITests "*) echo container ;; *" ViewingFlowsUITests "*) echo images ;; esac
}

# build/jobs.txt holds one job per line, "TAG|classes", longest first. worker W leases a simulator, clones it if need be,
# then takes the next unclaimed job (a directory made in build/jobs is the claim) until none is left.
# retire_now W: whether worker W stops taking classes: it is not the first, pressure is not normal and no newer worker runs.
retire_now() {
  [ "$1" -gt 1 ] && [ "$(pressure_level)" != 1 ] || return 1
  for rn in build/mem/active-*; do [ -e "$rn" ] && [ "${rn##*-}" -gt "$1" ] && return 1; done
  mem_note "simulator $1 retired"
  return 0
}
worker() {
  MEM_UP_FILE="build/mem/up-$1"
  : > "build/mem/active-$1"
  w_sim=$(lease_wait) || { echo "[worker $1] FAILED: no simulator"; : > "$MEM_UP_FILE"; return 0; }
  if ensure_clone "$w_sim"; then
    w_n=1
    while [ "$w_n" -le "$JOBCOUNT" ]; do
      if [ ! -d "build/jobs/$w_n" ] && retire_now "$1"; then break; fi
      if mkdir "build/jobs/$w_n" 2>/dev/null; then
        w_line=$(sed -n "${w_n}p" build/jobs.txt)
        w_tag=${w_line%%|*}
        group "$w_tag" "$w_sim" "${w_line#*|}" || true
        [ -e "build/group-$w_tag.status" ] || { echo "[$w_tag] FAILED: the job stopped before it finished"; echo 1 > "build/group-$w_tag.status"; }
      fi
      w_n=$((w_n + 1))
    done
  else
    echo "[worker $1] FAILED: $w_sim could not be made from the base simulator"
  fi
  release "$w_sim"
  rm -f "build/mem/active-$1"
  : > "$MEM_UP_FILE"
}

# run_jobs MAX: runs the jobs in build/jobs.txt on up to MAX simulators at once, while memory pressure is normal.
run_jobs() {
  JOBCOUNT=$(wc -l < build/jobs.txt | tr -d ' ')
  rm -rf build/jobs build/mem; mkdir build/jobs build/mem
  rj_want=$1; [ "$rj_want" -le "$JOBCOUNT" ] || rj_want=$JOBCOUNT
  rj_w=0; rj_pids=""; rj_peak=0; rj_refused=0; rj_t=$(date +%s)
  while :; do
    [ "$(ls build/jobs | wc -l | tr -d ' ')" -lt "$JOBCOUNT" ] || break   # every class is claimed
    rj_live=0; for p in $rj_pids; do kill -0 "$p" 2>/dev/null && rj_live=$((rj_live + 1)); done
    [ "$rj_w" -eq 0 ] || [ "$rj_live" -gt 0 ] || break
    [ "$(( $(date +%s) - rj_t ))" -lt 1500 ] || break
    if [ "$rj_live" -lt "$rj_want" ]; then
      if [ "$rj_w" -gt 0 ]; then
        [ -e "build/mem/up-$rj_w" ] || { sleep 1; continue; }   # the last worker has no test running yet
        rj_lvl=$(pressure_level)
        if [ "$rj_lvl" != 1 ]; then
          if [ "$rj_refused" = 0 ]; then rj_refused=1; mem_note "pressure reached $(pressure_name "$rj_lvl") at $(date +%H:%M:%S), simulator $((rj_w + 1)) not started"; fi
          sleep 2; continue
        fi
        rj_refused=0
      fi
      rj_w=$((rj_w + 1)); worker "$rj_w" & rj_pids="$rj_pids $!"
      rj_live=$((rj_live + 1)); [ "$rj_live" -le "$rj_peak" ] || rj_peak=$rj_live
    else sleep 1; fi
  done
  [ -n "$rj_pids" ] && wait $rj_pids || true
  if [ "$1" -gt 1 ]; then
    rj_peak=$(cat build/mem/up-*.started 2>/dev/null | sort -u | wc -l | tr -d ' ')   # distinct simulators that ran a test
    rj_why=$(paste -sd'|' - 2>/dev/null < build/mem/events | sed 's/|/, /g')
    if [ -z "$rj_why" ]; then
      if [ "$rj_peak" -lt "$1" ]; then rj_why="only $JOBCOUNT classes to run"; else rj_why="memory pressure stayed normal"; fi
    fi
    echo "simulators: $rj_peak of $1: $rj_why"
  fi
}

# How long a class is expected to take: its last full run, else 25 s a test.
class_weight() {
  if [ -f "$SIMSTATE/seconds-$1" ]; then cat "$SIMSTATE/seconds-$1"; else echo $(( $(expand_tests "$1" | wc -l) * 25 )); fi
}

# Stall check. XCUITest's accessibility work adds 60-200 ms to a main-thread stall. So the stall of the 70-passage
# capture (specs/001 Story 4, 100 ms) is measured on the app launched directly (simctl, no XCUITest) with the fixture
# of CaptureScaleFlowsUITests/test04. The app's stall meter (-uitest-probes) logs every stall over 50 ms and its restart.
# The capture opens at the restart. Its figures line with collect= ends the run. This reads that log. It fails if the
# log has no restart or no capture collection, because then nothing was measured.
STALL_LIMIT=100
STALL_WAIT=${STALL_WAIT:-60}   # seconds to wait for the capture's figures line
STALL_PAUSE=${STALL_PAUSE:-3}   # seconds for the log stream to attach before launch, and for rows drawn after the figures line
stall_wanted() { case " $requested " in *" CaptureScaleFlowsUITests "*) return 0 ;; *) return 1 ;; esac; }
stall_pending() { stall_wanted && ! is_cached stall-check; }

# stall_read: prints "<longest stall of the capture in ms> <1 when its collection finished>" from the log streamed so far
# (build/stall-log.txt). Prints nothing before the capture's restart.
stall_read() {
  awk 'index($0, "stall meter reset") { phase++; next }
       phase >= 1 && match($0, /stall [0-9]+ ms/) { n = substr($0, RSTART + 6, RLENGTH - 9) + 0; if (n > cmax) cmax = n }
       phase >= 1 && /figures .*collect=/ { cfig = 1 }
       END { if (phase >= 1) print cmax + 0, cfig + 0 }' build/stall-log.txt
}

# stall_check_on SIMULATOR_NAME: the leased, prepared simulator.
stall_check_on() {
  sc_id=$(simulator_id "$1")
  sc_png="$PWD/build/stall-fixture.png"
  rm -f "$sc_png"
  boot "$sc_id"
  ( export TEST_RUNNER_STALL_FIXTURE_PATH="$sc_png"
    run_tests build/stall-fixture.log 150 "" -scheme Literacy -destination "platform=iOS Simulator,id=$sc_id" -derivedDataPath build \
      -only-testing:LiteracyUITests/StallFixtureUITests -test-timeouts-enabled YES \
      -default-test-execution-time-allowance 60 -maximum-test-execution-time-allowance 120 )
  run_passed build/stall-fixture.log && [ -s "$sc_png" ] || { echo "stall check FAILED: the 70-passage fixture was not drawn (log: build/stall-fixture.log)"; return 1; }
  clear_archive "$sc_id"
  bounded 120 xcrun simctl install "$sc_id" build/Build/Products/Debug-iphonesimulator/Literacy.app   # the fixture run installed no app
  # Stream from before the launch (`log show` after the fact lagged the app's lines), for at most 100 s.
  : > build/stall-log.txt
  bounded 100 xcrun simctl spawn "$sc_id" log stream --level info --style compact \
    --predicate 'subsystem == "com.davidshi.literacy" AND category == "stall"' > build/stall-log.txt 2>&1 &
  sc_stream=$!
  sleep "$STALL_PAUSE"
  ( export SIMCTL_CHILD_LITERACY_DEBUG_CAPTURE="$sc_png"
    bounded 60 xcrun simctl launch "$sc_id" "$BUNDLE" \
      -uitest-translator installed -uitest-voice present -setupComplete YES \
      -uitest-probes ) > build/stall-launch.log 2>&1 \
    || { echo "stall check FAILED: the app did not launch (log: build/stall-launch.log)"; return 1; }
  # The capture opens 4 s after launch. Wait for its figures line, STALL_WAIT s at most.
  sc_t=$(date +%s); sc_result=""
  while :; do
    sc_result=$(stall_read)
    case "$sc_result" in *" 1") break ;; esac
    [ $(( $(date +%s) - sc_t )) -ge "$STALL_WAIT" ] && break
    sleep 2
  done
  sleep "$STALL_PAUSE"; sc_result=$(stall_read)   # rows drawn after the figures line count too
  bounded 30 xcrun simctl terminate "$sc_id" "$BUNDLE" 2>/dev/null || true
  pkill -TERM -P "$sc_stream" 2>/dev/null || true; kill -TERM "$sc_stream" 2>/dev/null || true; { wait "$sc_stream"; } 2>/dev/null || true
  echo "$sc_result" > build/stall-result.txt
  read -r sc_capture sc_collected <<< "$sc_result"
  if [ -z "$sc_result" ] || [ "$sc_collected" != 1 ]; then
    echo "stall check FAILED: the log does not show a finished 70-passage capture (result: '$sc_result'; logs: build/stall-launch.log, build/stall-log.txt)"; return 1
  fi
  echo "stall check: capture ${sc_capture} ms (limit ${STALL_LIMIT})"
  if [ "$sc_capture" -gt "$STALL_LIMIT" ]; then
    echo "stall check FAILED: over a limit above"; return 1
  fi
  echo "stall check PASSED"
}

# lease_all: every pool simulator at once, so no other run (of any worktree) has a simulator running while this one
# measures the main thread. A run that gets some but not all gives them back and tries again, so two runs
# cannot each hold part of the pool and wait for the rest. Waits at most 20 minutes.
lease_all() {
  la_t=$(date +%s)
  while :; do
    la_n=1; la_ok=1
    while [ "$la_n" -le "$POOL" ]; do
      try_lease "$NAME $la_n" || { la_ok=0; break; }
      la_n=$((la_n + 1))
    done
    [ "$la_ok" -eq 1 ] && return 0
    while [ "$la_n" -gt 1 ]; do la_n=$((la_n - 1)); release "$NAME $la_n"; done
    [ $(( $(date +%s) - la_t )) -ge 1200 ] && { echo "no free simulators after 20 minutes (see $LOCKS)" >&2; return 1; }
    sleep 2
  done
}

# stall_check: holds the whole pool, since the stall it measures is the main thread's and other simulators load the Mac.
# The unit and server tests of a full run (WHAT=all) start beside the simulator work. The check starts after both
# finish, so it measures a quiet Mac. Only runs of other worktrees matter then (the leases).
stall_check() {
  echo "== stall check"
  [ -z "$ALONGSIDE" ] || wait $UNIT $SERVER || true
  lease_all || { echo "stall check FAILED: no simulator"; return 1; }
  sck_sim="$NAME 1"
  sck_rc=0
  if ensure_clone "$sck_sim"; then stall_check_on "$sck_sim" || sck_rc=1; else echo "stall check FAILED: $sck_sim could not be made"; sck_rc=1; fi
  sck_n=1; while [ "$sck_n" -le "$POOL" ]; do release "$NAME $sck_n"; sck_n=$((sck_n + 1)); done
  [ "$sck_rc" -ne 0 ] || { : > "$CACHE_DIR/stall-check"; }
  return $sck_rc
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

# `all` runs unit and server beside the simulator work from the moment the build is done (the build itself would
# starve their timing-sensitive tests). Each leaves its verdict in a file, because a subshell cannot set status.
ALONGSIDE=""
start_alongside() {
  [ "$WHAT" = all ] && [ -z "$ALONGSIDE" ] || return 0
  ALONGSIDE=1
  rm -f build/unit-main.rc build/server.rc
  ( rc=0; unit_main || rc=1; echo $rc > build/unit-main.rc ) & UNIT=$!
  ( rc=0; server || rc=1; echo $rc > build/server.rc ) & SERVER=$!
}

# Builds once, then runs the classes as a queue on the pool simulators, longest first. The scale group runs alone after them.
ui() {
  echo "== simulator"
  KB="KeyboardFlowsUITests KeyboardTouchUITests"
  case "$WHAT" in
    keyboard) requested="$KB" ;;
    sim)      requested="CaptureFlowsUITests CaptureWordFlowsUITests LanguagesUITests CaptureBehaviourFlowsUITests CaptureReportFlowsUITests CaptureDeleteFlowsUITests CaptureCardFlowsUITests DeliveryFlowsUITests PracticeFlowsUITests PracticeSentenceFlowsUITests ConversationFlowsUITests ProgressFlowsUITests CharacterBreakdownFlowsUITests AlarmFlowsUITests ViewingFlowsUITests WordOfTheHourFlowsUITests CaptureScaleFlowsUITests" ;;
    *)        requested="$KB LanguagesUITests CaptureFlowsUITests CaptureWordFlowsUITests CaptureBehaviourFlowsUITests CaptureReportFlowsUITests CaptureDeleteFlowsUITests CaptureCardFlowsUITests DeliveryFlowsUITests PracticeFlowsUITests PracticeSentenceFlowsUITests ConversationFlowsUITests ProgressFlowsUITests CharacterBreakdownFlowsUITests AlarmFlowsUITests ViewingFlowsUITests WordOfTheHourFlowsUITests CaptureScaleFlowsUITests" ;;
  esac
  # `sim stall` is the stall check alone (no flow, so nothing but it is built for).
  STALL_ONLY=""
  if [ "$ONLY" = stall ]; then STALL_ONLY=1; ONLY=""; requested=CaptureScaleFlowsUITests; fi
  [ -n "$ONLY" ] && requested="$ONLY"
  # A name that matches nothing would run nothing and pass (#58).
  unknown=$(unknown_tests "$ONLY")
  [ -z "$unknown" ] || { echo "no such UI test or class in UITests/: $(echo $unknown); nothing run" >&2; status=1; return; }
  mkdir -p "$CACHE_ROOT"
  find "$CACHE_ROOT" -mindepth 1 -maxdepth 1 -type d -mtime +7 -exec rm -rf {} + 2>/dev/null || true
  CACHE_DIR="$CACHE_ROOT/$(build_hash)"
  mkdir -p "$CACHE_DIR"
  pending=""; [ -n "$STALL_ONLY" ] || pending=$(pending_tests "$requested")
  if [ -z "$pending" ] && ! stall_pending; then
    echo "every requested test already passed on this code ($CACHE_DIR); nothing built or run. TEST_FORCE=1 runs them again."
    start_alongside
    echo "simulator PASSED (cached, $(elapsed) s)"; return
  fi
  xcodegen generate >/dev/null
  bounded 600 xcodebuild build-for-testing -scheme Literacy -destination "generic/platform=iOS Simulator" -derivedDataPath build \
    -only-testing:LiteracyUITests > build/test-build.log 2>&1 || { grep -E "error:" build/test-build.log | sort -u | head -10; status=1; return; }
  start_alongside
  check_no_server_identity || { status=1; return; }
  FP=$(fingerprint)
  rm -f build/group-*.status
  rm -rf /tmp/literacy-keyboard-shots
  # The queue has one job per class. An explicit list of classes is one job per class. One class or one test is one job.
  # Classes with nothing left to run are reported at once. The rest run longest first. The scale group seeds
  # 10,000 words and its timings are read with nothing else running, so it runs alone after the queue.
  : > build/jobs.txt; TAGS=""; scale=""
  if [ -n "$STALL_ONLY" ]; then
    :
  elif [ -n "$ONLY" ]; then
    # Several classes in one argument: one job per class (its own group and 600 s), with the class's named tests together,
    # as the no-argument run queues them. One class (or one test) stays one job.
    only_classes=$(for o in $ONLY; do echo "${o%%/*}"; done | awk '!seen[$0]++')
    if [ "$(echo "$only_classes" | wc -l | tr -d ' ')" -le 1 ]; then
      [ -z "$pending" ] || { echo "one|$ONLY" >> build/jobs.txt; TAGS=one; }
    else
      for c in $only_classes; do
        items=""; for o in $ONLY; do [ "${o%%/*}" = "$c" ] && items="$items $o"; done
        items=${items# }
        if [ -z "$(pending_tests "$items")" ]; then
          echo "[$c] skipped, all passed on this code already"; echo 0 > "build/group-$c.status"
        elif [ "$c" = CaptureScaleFlowsUITests ] && [ "$items" = "$c" ]; then
          scale=$c
        else
          echo "$(class_weight "$c") $c|$items" >> build/jobs.txt
        fi
        TAGS="$TAGS $c"
      done
      sort -rn -o build/jobs.txt build/jobs.txt
      sed -i '' -e 's/^[0-9]* //' build/jobs.txt
    fi
  else
    for c in $requested; do
      if [ -z "$(pending_tests "$c")" ]; then
        echo "[$c] skipped, all passed on this code already"; echo 0 > "build/group-$c.status"
      elif [ "$c" = CaptureScaleFlowsUITests ]; then
        scale=$c
      else
        echo "$(class_weight "$c") $c|$c" >> build/jobs.txt
      fi
      TAGS="$TAGS $c"
    done
    sort -rn -o build/jobs.txt build/jobs.txt
    sed -i '' -e 's/^[0-9]* //' build/jobs.txt
  fi
  [ -s build/jobs.txt ] && run_jobs "$POOL"
  if [ -n "$scale" ]; then
    echo "$scale|$scale" > build/jobs.txt; run_jobs 1
  fi
  stall_ran=""
  if stall_wanted && stall_pending; then stall_ran=1; stall_check || status=1; fi
  for tag in $TAGS; do
    [ -e "build/group-$tag.status" ] || { echo "[$tag] never finished"; status=1; }
  done
  ran=0
  for f in build/group-*.status; do
    [ -e "$f" ] || continue
    ran=1
    [ "$(cat "$f")" = 0 ] || status=1
  done
  [ "$ran" -eq 1 ] || [ -n "$stall_ran" ] || status=1
  echo "simulator $([ $status -eq 0 ] && echo PASSED || echo FAILED) ($(elapsed) s)"
}

case "$WHAT" in
  unit) unit_main && rc=0 || rc=1; unit_latency $rc || status=1 ;;
  server) server || status=1 ;;
  keyboard|sim) ui ;;
  all)
    ui
    start_alongside   # when the build failed
    wait $UNIT $SERVER || true
    unit_latency "$(cat build/unit-main.rc 2>/dev/null || echo 1)" || status=1
    [ "$(cat build/server.rc 2>/dev/null || echo 1)" = 0 ] || status=1 ;;
  *) echo "usage: tools/test.sh [unit|keyboard|sim|server|all] [UITestClass[/testName]]" >&2; exit 2 ;;
esac
echo "$([ $status -eq 0 ] && echo ALL PASSED || echo FAILED) in $(elapsed) s"
exit $status
