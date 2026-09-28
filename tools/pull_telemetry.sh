#!/usr/bin/env bash
# Copy on-device telemetry (capture events, handled errors, Debug-mode benchmarks) off the
# connected iPhone and print a summary: counts by outcome, the latest captures step by step, and
# errors and benchmarks in full. The raw JSON is left in the printed folder for grepping.
# Nothing is written back to the phone or deleted — pulling is read-only.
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
benchmarks = sorted(folder.glob("*.benchmark.json"))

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

events, errors, benchmarks = load(events), load(errors), load(benchmarks)
print(f"raw files: {folder}")
print(f"{len(events)} event(s), {len(errors)} error(s), {len(benchmarks)} benchmark(s)")
if events:
    print(f"events: {events[0]['createdAt']} .. {events[-1]['createdAt']}")
    outcomes = {}
    for e in events:
        outcomes[e.get("outcome", "?")] = outcomes.get(e.get("outcome", "?"), 0) + 1
    print("outcomes: " + ", ".join(f"{k} {v}" for k, v in sorted(outcomes.items())))
    print()
    for e in events[-10:]:
        steps = []
        for st in e.get("steps", []):
            part = f"{st['name']} {st['outcome']}"
            if "atMs" in st: part += f" @{st['atMs']}ms"
            if "done" in st: part += f" {st['done']}" + (f"/{st['total']}" if "total" in st else "")
            if "note" in st: part += f" ({st['note']})"
            steps.append(part)
        words = f" · {e['wordsCollected']} words, {e.get('wordsNew', 0)} new" if "wordsCollected" in e else ""
        print(f"{e['createdAt']} [{e.get('languagePairID', '?')}] {e.get('outcome', '?')}: " + " · ".join(steps) + words)
if errors:
    print(f"errors: {errors[0]['createdAt']} .. {errors[-1]['createdAt']}")
    print()
    for e in errors:
        print(f"{e['createdAt']} [{e.get('languagePairID', '?')}] @{e.get('stage', '?')}: {e.get('message', '')}")
for b in benchmarks:
    print()
    print(f"benchmark {b['createdAt']} ({b.get('appVersion', '?')})")
    for line in b.get("lines", []):
        print("  " + line)
PY
