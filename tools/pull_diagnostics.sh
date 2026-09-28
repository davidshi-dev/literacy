#!/usr/bin/env bash
# Print the debug diagnostics log (capture timings, translation benchmark) from the iPhone.
set -euo pipefail
cd "$(dirname "$0")/.."
DEVICE="${1:-$(xcrun devicectl list devices 2>/dev/null | grep -E 'connected|available' | grep -vE 'simulated|unavailable' \
  | grep -oE '[0-9A-F]{8}-[0-9A-F]{16}' | head -1)}"
[[ -n "$DEVICE" ]] || { echo "No iPhone connected." >&2; exit 1; }
OUT="$(mktemp -d)"
xcrun devicectl device copy from --quiet --device "$DEVICE" \
  --domain-type appDataContainer --domain-identifier com.davidshi.literacy \
  --source Documents/Diagnostics/diagnostics.log --destination "$OUT/diagnostics.log"
cat "$OUT/diagnostics.log"
