# Sourced by the tools scripts (POSIX sh).
# bounded SECONDS COMMAND...: runs the command and stops it after SECONDS (macOS has no timeout(1)).
# `{ wait; } 2>/dev/null`: the shell, not wait, prints a "Terminated" job notice for a signalled job, so the group is silenced.
# When the command finishes first the watchdog and its sleep are killed before they can print: the message means a real stop.
bounded() {
  limit=$1; shift
  "$@" & pid=$!
  ( sleep "$limit"; echo "stopping '$*' after ${limit}s" >&2; kill -TERM "$pid" 2>/dev/null
    sleep 5; kill -KILL "$pid" 2>/dev/null ) & dog=$!
  rc=0; wait "$pid" || rc=$?
  # Freeze the watchdog so it forks nothing more, kill its sleep, then it: no process outlives bounded (a TERM trap can
  # miss a signal that arrives while the watchdog is still starting its sleep).
  kill -STOP "$dog" 2>/dev/null; pkill -P "$dog" 2>/dev/null || true; kill -KILL "$dog" 2>/dev/null; { wait "$dog"; } 2>/dev/null || true
  return $rc
}
