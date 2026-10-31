# Sourced by the tools scripts (POSIX sh).
# bounded SECONDS COMMAND...: runs the command and stops it after SECONDS (macOS has no timeout(1)).
# When the command finishes first the watchdog is told to stop (TERM) and ends quietly: the message means a real stop.
bounded() {
  limit=$1; shift
  "$@" & pid=$!
  ( trap 'kill "$sp" 2>/dev/null; exit 0' TERM; sleep "$limit" & sp=$!; wait "$sp"
    echo "stopping '$*' after ${limit}s" >&2; kill -TERM "$pid" 2>/dev/null; sleep 5; kill -KILL "$pid" 2>/dev/null ) & dog=$!
  rc=0; wait "$pid" || rc=$?
  kill -TERM "$dog" 2>/dev/null; wait "$dog" 2>/dev/null || true
  return $rc
}
