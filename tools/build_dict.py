#!/usr/bin/env python3
"""Build LiteracyKit's bundled dictionary from CC-CEDICT.

    python3 tools/build_dict.py --download          # fetch latest CC-CEDICT and word frequencies, build
    python3 tools/build_dict.py --input cedict.txt  # build from a local file
    python3 tools/build_dict.py --query 天气         # look up in the built database

Output schema is specs/001-screenshot-translate-and-capture/data-model.md.
CC-CEDICT is CC BY-SA 4.0; word frequencies come from jieba's dict.txt (MIT). See docs/LICENSES.md.
"""
import argparse
import datetime
import gzip
import json
import re
import sqlite3
import sys
import unicodedata
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "Packages/LiteracyKit/Sources/LiteracyKit/Resources/cedict.sqlite"
CACHE = ROOT / "tools/.cache/cedict_1_0_ts_utf-8_mdbg.txt"
FREQ_CACHE = ROOT / "tools/.cache/jieba_dict.txt"
FREQ_URL = "https://raw.githubusercontent.com/fxsjy/jieba/master/jieba/dict.txt"
CEDICT_URL = "https://www.mdbg.net/chinese/export/cedict/cedict_1_0_ts_utf-8_mdbg.txt.gz"

LINE = re.compile(r"^(\S+) (\S+) \[([^\]]*)\] /(.*)/\s*$")
TONE_MARKS = {
    "a": "āáǎàa", "e": "ēéěèe", "i": "īíǐìi",
    "o": "ōóǒòo", "u": "ūúǔùu", "ü": "ǖǘǚǜü",
}


def syllable_to_marks(syl: str) -> str:
    """'hao3' -> 'hǎo', 'lu:4' -> 'lǜ', 'r5' -> 'r'. Non-syllables pass through."""
    m = re.fullmatch(r"([A-Za-zü:]+)([1-5])", syl)
    if not m:
        return syl.replace("u:", "ü").replace("U:", "Ü")
    body, tone = m.group(1).replace("u:", "ü").replace("U:", "Ü"), int(m.group(2))
    if tone == 5:
        return body
    lower = body.lower()
    # Standard placement: a or e takes the mark; in 'ou' the o; otherwise the last vowel.
    if "a" in lower:
        idx = lower.index("a")
    elif "e" in lower:
        idx = lower.index("e")
    elif "ou" in lower:
        idx = lower.index("o")
    else:
        idx = max((i for i, c in enumerate(lower) if c in "iouü"), default=-1)
        if idx < 0:
            return body
    vowel = lower[idx]
    marked = TONE_MARKS[vowel][tone - 1]
    if body[idx].isupper():
        marked = marked.upper()
    return body[:idx] + marked + body[idx + 1:]


def numbered_to_marks(pinyin: str) -> str:
    return " ".join(syllable_to_marks(s) for s in pinyin.split())


def plain(pinyin_marked: str) -> str:
    """'Tiān qì' -> 'tianqi', 'nǚ' -> 'nu' (toneless, lowercase, letters only, ü -> u)."""
    s = unicodedata.normalize("NFD", pinyin_marked)
    s = "".join(c for c in s if not unicodedata.combining(c))
    return re.sub(r"[^a-z]", "", s.lower())


def parse(lines):
    release = None
    for raw in lines:
        if raw.startswith("#"):
            m = re.match(r"#! date=(\S+)", raw)
            if m:
                release = m.group(1)
            continue
        m = LINE.match(raw.strip())
        if not m:
            continue
        trad, simp, py, defs = m.groups()
        definitions = [d for d in defs.split("/") if d]
        marked = numbered_to_marks(py)
        yield release, (simp, trad, marked, plain(marked), json.dumps(definitions, ensure_ascii=False))


# Senses that only point at another entry say nothing about meaning.
CROSS_REFERENCE = ("variant of", "old variant of", "see ", "see also", "used in", "cl:", "abbr. for",
                   "also written", "erhua variant", "japanese variant", "taiwan pr.", "also pr.")


def senses(definitions):
    """Lowercase search forms of a word's senses: each ';'-separated meaning on its own, without
    bracketed notes, a leading "to "/"a "/"an "/"the ", or cross-references.
    'to eat; to consume (food)' -> 'eat', 'consume'."""
    seen = []
    for definition in definitions:
        if definition.strip().lower().startswith(CROSS_REFERENCE):
            continue
        for part in definition.split(";"):
            sense = re.sub(r"\[[^\]]*\]", "", part.strip().lower())  # pinyin notes: 只[zhi1]
            sense = re.sub(r"\([^)]*\)", " ", sense)  # bracketed notes
            sense = " ".join(sense.split())
            sense = re.sub(r"^(to|a|an|the) ", "", sense).strip()
            if sense and sense not in seen:
                seen.append(sense)
    return seen


def load_frequencies(path: Path):
    """jieba dict.txt lines are 'word count tag'; the count is the word's frequency."""
    freq = {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            parts = line.split()
            if len(parts) >= 2 and parts[1].isdigit():
                freq[parts[0]] = int(parts[1])
    return freq


def build(lines, out: Path, frequencies=None):
    out.parent.mkdir(parents=True, exist_ok=True)
    if out.exists():
        out.unlink()
    db = sqlite3.connect(out)
    db.executescript("""
        CREATE TABLE entries(
            id INTEGER PRIMARY KEY,
            simplified TEXT NOT NULL,
            traditional TEXT NOT NULL,
            pinyin TEXT NOT NULL,
            pinyin_plain TEXT NOT NULL,
            definitions TEXT NOT NULL,
            frequency INTEGER NOT NULL DEFAULT 0,
            sense_count INTEGER NOT NULL DEFAULT 0
        );
        CREATE TABLE senses(entry_id INTEGER NOT NULL, sense TEXT NOT NULL);
        CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT);
    """)
    release, rows = None, []
    for rel, row in parse(lines):
        release = release or rel
        rows.append(row)
    frequencies = frequencies or {}
    for row in rows:
        entry_senses = senses(json.loads(row[4]))
        cursor = db.execute(
            "INSERT INTO entries(simplified, traditional, pinyin, pinyin_plain, definitions, frequency, sense_count)"
            " VALUES (?,?,?,?,?,?,?)",
            row + (frequencies.get(row[0], 0), len(entry_senses)),
        )
        db.executemany("INSERT INTO senses(entry_id, sense) VALUES (?,?)",
                       [(cursor.lastrowid, sense) for sense in entry_senses])
    db.execute("CREATE INDEX entries_simplified ON entries(simplified)")
    db.execute("CREATE INDEX senses_sense ON senses(sense)")
    # Whole-word and stemmed search ("eating" finds "eat"); exact and prefix use the index above.
    db.execute("CREATE VIRTUAL TABLE sense_fts USING fts5(sense, content='senses', content_rowid='rowid', "
               "tokenize='porter unicode61')")
    db.execute("INSERT INTO sense_fts(rowid, sense) SELECT rowid, sense FROM senses")
    db.executemany("INSERT INTO meta VALUES (?,?)", [
        ("cedict_release", release or "unknown"),
        ("build_date", datetime.date.today().isoformat()),
        ("entry_count", str(len(rows))),
        ("frequency_source", "jieba dict.txt" if frequencies else "none"),
    ])
    db.commit()
    db.execute("VACUUM")
    db.close()
    return len(rows), release


def download() -> Path:
    CACHE.parent.mkdir(parents=True, exist_ok=True)
    with urllib.request.urlopen(CEDICT_URL) as r:
        CACHE.write_bytes(gzip.decompress(r.read()))
    return CACHE


def download_frequencies() -> Path:
    FREQ_CACHE.parent.mkdir(parents=True, exist_ok=True)
    with urllib.request.urlopen(FREQ_URL) as r:
        FREQ_CACHE.write_bytes(r.read())
    return FREQ_CACHE


def query(word: str):
    db = sqlite3.connect(OUT)
    for py, defs in db.execute("SELECT pinyin, definitions FROM entries WHERE simplified = ?", (word,)):
        print(f"{word} ({py}): {'; '.join(json.loads(defs))}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--download", action="store_true")
    ap.add_argument("--input", type=Path)
    ap.add_argument("--output", type=Path, default=OUT)
    ap.add_argument("--query")
    args = ap.parse_args()
    if args.query:
        return query(args.query)
    src = download() if args.download else (args.input or CACHE)
    if not src.exists():
        sys.exit(f"no input: {src} (use --download)")
    if args.download or not FREQ_CACHE.exists():
        download_frequencies()
    with open(src, encoding="utf-8") as f:
        n, release = build(f, args.output, load_frequencies(FREQ_CACHE))
    size = args.output.stat().st_size / 1024 / 1024
    print(f"wrote {args.output} — {n} entries, release {release}, {size:.1f} MiB")


if __name__ == "__main__":
    main()
