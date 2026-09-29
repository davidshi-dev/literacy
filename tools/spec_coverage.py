#!/usr/bin/env python3
"""List spec requirements (FR-/SC-) that no check or task mentions.

For each specs/NNN-name/spec.md, every "**FR-xxx**" / "**SC-xxx**" it defines should appear in that
spec's quickstart.md (device checklist) or tasks.md (also `collection-` files). Ranges such as "FR-010–FR-014" and
"FR-013/013a" count for every ID they span. Draft specs are skipped. Exit status is 1 if anything is uncovered.

    tools/spec_coverage.py            # all specs
    tools/spec_coverage.py 003 009    # only these
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ID = re.compile(r"\b(FR|SC)-(\d+)([a-z]?)\b")
DEFINED = re.compile(r"^(?:- \*\*|\| )((?:FR|SC)-\d+[a-z]?)(?:\*\*| \|)", re.M)
KEY = lambda i: (i[:2], int(re.match(r"\w+-(\d+)", i).group(1)), i[-1] if i[-1].isalpha() else "")


def mentioned(text: str, defined: list[str]) -> set[str]:
    found = {f"{k}-{n}{s}" for k, n, s in ID.findall(text)}
    # "FR-010–FR-014" spans every defined ID between the two.
    for a, b in re.findall(r"((?:FR|SC)-\d+[a-z]?)\s*[–-]\s*(?:(?:FR|SC)-)?(\d+[a-z]?)", text):
        end = f"{a[:2]}-{b}"
        if a in defined and end in defined:
            found |= {i for i in defined if KEY(a) <= KEY(i) <= KEY(end)}
    # "FR-013/013a/013b"
    for m in re.finditer(r"\b((?:FR|SC)-)(\d+[a-z]?)((?:/\d+[a-z]?)+)", text):
        found |= {m.group(1) + p for p in [m.group(2)] + m.group(3).strip("/").split("/")}
    return found


def main(only: list[str]) -> int:
    missing_any = False
    for spec in sorted(ROOT.glob("specs/*/spec.md")):
        folder = spec.parent
        if only and not any(folder.name.startswith(o) for o in only):
            continue
        text = spec.read_text()
        if re.search(r"^\*\*Status\*\*: Draft", text, re.M):
            print(f"{folder.name}: draft, skipped")
            continue
        defined = sorted(set(DEFINED.findall(text)), key=KEY)
        checks = "\n".join(p.read_text() for pattern in ("*quickstart.md", "*tasks.md")
                           for p in sorted(folder.glob(pattern)))
        covered = mentioned(checks, defined)
        missing = [i for i in defined if i not in covered]
        print(f"{folder.name}: {len(defined) - len(missing)}/{len(defined)} covered"
              + (f"; not in a quickstart or tasks file: {', '.join(missing)}" if missing else ""))
        missing_any |= bool(missing)
    return 1 if missing_any else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
