# Sourced by the tools scripts (POSIX sh).
# bounded SECONDS COMMAND...: runs the command and stops it after SECONDS (macOS has no timeout(1)).
bounded() {
  limit=$1; shift
  "$@" & pid=$!
  ( sleep "$limit"; echo "stopping '$*' after ${limit}s" >&2; kill -TERM "$pid" 2>/dev/null; sleep 5; kill -KILL "$pid" 2>/dev/null ) & dog=$!
  rc=0; wait "$pid" || rc=$?
  pkill -P "$dog" 2>/dev/null; kill "$dog" 2>/dev/null; wait "$dog" 2>/dev/null || true
  return $rc
}
