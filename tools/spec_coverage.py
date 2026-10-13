#!/usr/bin/env python3
"""Check each spec's user stories: a status, a check, and no leftover FR-/SC- IDs.

For each specs/NNN-name/spec.md, every "### Story N: Title (P1) · Met | Partly met | Not met" must carry
one of the three statuses, and, unless Met (in a non-Draft spec), be named in that spec's quickstart.md or tasks.md
("Story 2", "Stories 1, 3" or "Stories 1–3", also `*quickstart.md` / `*tasks.md` variants). Old
requirement or success-criterion IDs (FR-001, SC-004) in a spec are reported: the spec no longer has any.
Exit status is 1 if a story has no status or, unmet, no task, or an old ID is left.

    tools/spec_coverage.py            # all specs
    tools/spec_coverage.py 003 009    # only these
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
STORY = re.compile(r"^### Story (\d+): (.+?)(?: · (Met|Partly met|Not met))?\s*$", re.M)
OLD_ID = re.compile(r"\b(?:FR|SC)-\d{3}[a-z]?\b")


def mentioned(text: str) -> set[int]:
    """Story numbers named in a quickstart or tasks file."""
    found = {int(n) for n in re.findall(r"\bStor(?:y|ies)\s+(\d+)\b", text)}
    for lst in re.findall(r"\bStories\s+((?:\d+\s*(?:[,–-]|and|&)?\s*)+)", text):
        nums = [int(n) for n in re.findall(r"\d+", lst)]
        found |= set(nums)
        for a, b in re.findall(r"(\d+)\s*[–-]\s*(\d+)", lst):
            found |= set(range(int(a), int(b) + 1))
    return found


def main(only: list[str]) -> int:
    failed = False
    for spec in sorted(ROOT.glob("specs/*/spec.md")):
        folder = spec.parent
        if only and not any(folder.name.startswith(o) for o in only):
            continue
        text = spec.read_text()
        draft = bool(re.search(r"^\*\*Status\*\*: Draft", text, re.M))
        stories = STORY.findall(text)
        problems = []
        if not stories:
            problems.append("no stories")
        no_status = [n for n, _, st in stories if not st]
        if no_status:
            problems.append("no status: " + ", ".join(f"Story {n}" for n in no_status))
        old = sorted(set(OLD_ID.findall(text)))
        if old:
            problems.append("old IDs left: " + ", ".join(old))
        checks = "\n".join(p.read_text() for pattern in ("*quickstart.md", "*tasks.md")
                           for p in sorted(folder.glob(pattern)))
        if not draft:
            covered = mentioned(checks)
            unchecked = [n for n, _, st in stories if st != "Met" and int(n) not in covered]
            if unchecked:
                problems.append("no check or task: " + ", ".join(f"Story {n}" for n in unchecked))
        met = sum(1 for _, _, st in stories if st == "Met")
        print(f"{folder.name}: {met}/{len(stories)} stories met"
              + (" (draft)" if draft else "")
              + ("; " + "; ".join(problems) if problems else ""))
        failed |= bool(problems)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
