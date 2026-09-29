#!/usr/bin/env python3
"""Merge pulled feedback reports (backlog/inbox/*.json) into docs/backlog.md.

Adds one table row and one details section per new report, keyed by the report's short id;
reports already in the backlog are skipped, so running it twice is harmless. Word reports
(008-recognition-quality) hold captured passage text, so they stay in the gitignored inbox for the backtest and never
reach the committed backlog. Writes
backlog/inbox/pulled.json (every id seen) for tools/pull_feedback.sh to send back to the phone.
Status and Spec columns are edited by hand (new → planned → done).
"""
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
INBOX = ROOT / "backlog/inbox"
BACKLOG = ROOT / "docs/backlog.md"

HEADER = """# Backlog

Bugs and feature ideas filed from the app (More → Reports), pulled with `tools/pull_feedback.sh`.
Edit **Status** (new → planned → done) and **Spec** by hand when triaging.

| ID | Kind | Summary | Status | Spec | Filed |
|----|------|---------|--------|------|-------|
"""
DETAILS = "\n## Details\n"


def short(report_id: str) -> str:
    return report_id.split("-")[0].lower()


def one_line(text: str, limit: int = 80) -> str:
    text = " ".join(text.split()).replace("|", "\\|")
    return text if len(text) <= limit else text[: limit - 1] + "…"


def main():
    reports = sorted(
        (json.loads(p.read_text()) for p in INBOX.glob("*.json")
         if p.name not in ("pulled.json", "backtest-results.json")),
        key=lambda r: r["createdAt"],
    )
    text = BACKLOG.read_text() if BACKLOG.exists() else HEADER + DETAILS
    known = set(re.findall(r"^\| `([0-9a-f]{8})` \|", text, flags=re.M))
    table, details = text.split(DETAILS, 1) if DETAILS in text else (text, "")

    added = 0
    for r in reports:
        sid = short(r["id"])
        if sid in known or r["kind"] == "word":
            continue
        kind = "🐞 bug" if r["kind"] == "bug" else "💡 feature"
        table = table.rstrip("\n") + f"\n| `{sid}` | {kind} | {one_line(r['description'])} | new | | {r['createdAt'][:10]} |\n"
        lines = [f"\n### `{sid}` — {one_line(r['description'], 60)}", "", r["description"].strip(), ""]
        if r.get("expected"):
            lines += [f"**Expected:** {r['expected'].strip()}", ""]
        lines += [f"- Screen: {r['screen']}", f"- Version: {r['appVersion']}", f"- Filed: {r['createdAt']}"]
        if r.get("telemetry"):
            lines.append("- Telemetry at filing time:")
            lines += [f"  - `{e['summary']}`" for e in r["telemetry"]]
        for label, name in (("Original screenshot", f"{r['id']}.png"), ("Translated view", f"{r['id']}-translated.png")):
            if (INBOX / name).exists():
                lines.append(f"- {label} (local only, gitignored): `backlog/inbox/{name}`")
        if r.get("passages"):
            # Passage text is private: only the count goes in the committed backlog; the text stays in the inbox JSON.
            lines.append(f"- Passages with translations and words: {len(r['passages'])} (in `backlog/inbox/{r['id']}.json`)")
        details += "\n".join(lines) + "\n"
        added += 1

    BACKLOG.write_text(table.rstrip("\n") + "\n" + DETAILS + details)
    (INBOX / "pulled.json").write_text(json.dumps([r["id"] for r in reports]))
    print(f"{added} new report(s) added to {BACKLOG.relative_to(ROOT)} ({len(reports)} in inbox)")


if __name__ == "__main__":
    main()
