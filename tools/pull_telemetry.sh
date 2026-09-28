#!/usr/bin/env bash
# Copy on-device telemetry (capture events + handled errors) off the connected iPhone and print a
# summary: counts, oldest/newest timestamps, and the errors in full (they're rarer and most
# diagnostic). Nothing is written back to the phone or deleted — pulling is read-only.
#
#   tools/pull_telemetry.sh [device-name-or-udid]
set -euo pipefail
cd "$(dirname "$0")/.."

BUNDLE=com.davidshi.literacy
DEVICE="${1:-$(xcrun devicectl list devices 2>/dev/null | grep -E 'connected|available' | grep -vE 'simulated|unavailable' \
  | grep -oE '[0-9A-F]{8}-[0-9A-F]{16}' | head -1)}"
if [[ -z "$DEVICE" ]]; then
  echo "No paired iPhone found. Connect it (cable or same Wi-Fi) and unlock it." >&2
  exit 1
fi

OUT="$(mktemp -d)"
xcrun devicectl device copy from --quiet --device "$DEVICE" \
  --domain-type appDataContainer --domain-identifier "$BUNDLE" \
  --source Documents/Telemetry --destination "$OUT" 2>/dev/null \
  || { echo "No telemetry yet."; exit 0; }

python3 - "$OUT/Telemetry" <<'PY'
import json
import sys
from pathlib import Path

folder = Path(sys.argv[1])
events = sorted(folder.glob("*.event.json"))
errors = sorted(folder.glob("*.error.json"))

if not events and not errors:
    print("No telemetry yet.")
    sys.exit(0)

def load(paths):
    out = []
    for p in paths:
        try:
            out.append(json.loads(p.read_text()))
        except (json.JSONDecodeError, OSError):
            continue
    out.sort(key=lambda e: e.get("createdAt", ""))
    return out

events, errors = load(events), load(errors)
print(f"{len(events)} event(s), {len(errors)} error(s)")
if events:
    print(f"events: {events[0]['createdAt']} .. {events[-1]['createdAt']}")
if errors:
    print(f"errors: {errors[0]['createdAt']} .. {errors[-1]['createdAt']}")
    print()
    for e in errors:
        print(f"{e['createdAt']} [{e.get('languagePairID', '?')}] @{e.get('stage', '?')}: {e.get('message', '')}")
PY
