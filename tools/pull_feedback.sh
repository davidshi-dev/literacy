#!/usr/bin/env bash
# Copy in-app feedback reports off the connected iPhone into backlog/inbox/ (gitignored), then tell
# the app which reports were pulled so it deletes their images. Bugs and ideas are triaged as GitHub
# issues.
#
#   tools/pull_feedback.sh [device-name-or-udid]
set -euo pipefail
cd "$(dirname "$0")/.."

BUNDLE=com.davidshi.literacy
DEVICE="${1:-$(xcrun devicectl list devices 2>/dev/null | grep -E 'connected|available' | grep -vE 'simulated|unavailable' | grep -i 'iphone' \
  | grep -oE '[0-9A-F]{8}-[0-9A-F]{16}' | head -1)}"
if [[ -z "$DEVICE" ]]; then
  echo "No paired iPhone found. Connect it (cable or same Wi-Fi) and unlock it." >&2
  exit 1
fi

mkdir -p backlog/inbox
xcrun devicectl device copy from --quiet --device "$DEVICE" \
  --domain-type appDataContainer --domain-identifier "$BUNDLE" \
  --source Documents/Feedback --destination backlog/inbox 2>/dev/null \
  || { echo "No reports on the phone yet (or literacy isn't installed)."; exit 0; }

python3 - <<'PY'
import json
from pathlib import Path

inbox = Path("backlog/inbox")
ids = [json.loads(p.read_text())["id"] for p in inbox.glob("*.json")
       if p.name not in ("pulled.json", "backtest-results.json")]
(inbox / "pulled.json").write_text(json.dumps(ids))
print(f"{len(ids)} report(s) in backlog/inbox/")
PY

xcrun devicectl device copy to --quiet --device "$DEVICE" \
  --domain-type appDataContainer --domain-identifier "$BUNDLE" \
  --source backlog/inbox/pulled.json --destination Documents/Feedback/pulled.json
echo "Sent pulled.json; images are deleted on the phone next time literacy opens."
