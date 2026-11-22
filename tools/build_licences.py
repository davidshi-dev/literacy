#!/usr/bin/env python3
"""Build the licence texts the app ships (Packages/LiteracyKit/Sources/LiteracyKit/Resources/licences.txt).

    python3 tools/build_licences.py

The librime packager's own third-party notices and licence texts (its release asset third-party-notices.zip), the
packager's licence, the MIT licences of jieba and the HSK 3.0 list, cjk-decomp's notice with the Apache-2.0 text and the Unicode licence, each downloaded from the URL pinned in
`tools/licences.lock` and refused unless its sha256 matches. The About screen's "Licences" screen shows the file in full
(docs/LICENSES.md). Moving to a newer librime-xcframework release means updating the lock with the new hashes.
"""
import hashlib
import io
import json
import sys
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
LOCK = ROOT / "licences.lock"
CACHE = ROOT / ".cache" / "licences"
OUT = ROOT.parent / "Packages/LiteracyKit/Sources/LiteracyKit/Resources/licences.txt"
DOWNLOAD_SECONDS = 60


def fetch(entry: dict, cache: Path = CACHE) -> bytes:
    """The bytes of a pinned input, from the cache or downloaded; exits saying so when the hash differs."""
    path = cache / entry["file"]
    if not path.exists():
        cache.mkdir(parents=True, exist_ok=True)
        with urllib.request.urlopen(entry["url"], timeout=DOWNLOAD_SECONDS) as response:
            path.write_bytes(response.read())
    data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != entry["sha256"]:
        sys.exit(f"{entry['name']}: {path} does not match the sha256 pinned in {LOCK.name}; "
                 f"delete it to download again, or update the lock deliberately")
    return data


def text(body: bytes) -> str:
    """A licence text as UTF-8; a few upstream files are Latin-1 (a bare (C) sign)."""
    try:
        return body.decode("utf-8")
    except UnicodeDecodeError:
        return body.decode("latin-1")


def assemble(files: dict) -> str:
    """One text: each section under a rule and its title, the zip's texts in path order, a text shared by several files once."""
    def section(title: str, body: bytes) -> str:
        return f"{'=' * 72}\n{title}\n{'=' * 72}\n\n{text(body).strip()}\n\n"
    parts = [section("Input engine: librime and what it contains (librime-xcframework THIRD_PARTY_NOTICES.md)",
                     files["THIRD_PARTY_NOTICES.md"]),
             section("Input engine packaging licence (librime-xcframework LICENSE.txt)", files["LICENSE.txt"])]
    # The zip repeats one text under many names (every Boost library). Show the text once, under all its names.
    names_by_text = {}
    with zipfile.ZipFile(io.BytesIO(files["third-party-notices.zip"])) as bundle:
        for name in sorted(n for n in bundle.namelist() if n.endswith(".txt")):
            names_by_text.setdefault(text(bundle.read(name)).strip(), []).append(name.split("third-party-notices/", 1)[-1])
    for body, names in sorted(names_by_text.items(), key=lambda item: item[1][0]):
        parts.append(section(", ".join(names), body.encode("utf-8")))
    parts.append(section("Word frequencies: jieba (MIT)", files["jieba-LICENSE"]))
    parts.append(section("Word levels: HSK 3.0 list (MIT)", files["hsk30-LICENSE"]))
    parts.append(section("Character parts: cjk-decomp (taken under Apache-2.0; converted to SQLite, parts given roles)",
                         files["cjk-decomp-README.md"] + b"\n\n" + files["apache-2.0-LICENSE.txt"]))
    parts.append(section("Radical forms: Unicode Character Database (Unicode License v3)", files["unicode-LICENSE.txt"]))
    return "".join(parts)


def main() -> None:
    inputs = json.loads(LOCK.read_text())["inputs"]
    OUT.write_text(assemble({entry["file"]: fetch(entry) for entry in inputs}), encoding="utf-8")
    print(f"wrote {OUT} ({OUT.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
