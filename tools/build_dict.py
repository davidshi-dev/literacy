#!/usr/bin/env python3
"""Build LiteracyKit's bundled dictionary from CC-CEDICT.

    python3 tools/build_dict.py --download          # fetch latest CC-CEDICT and word frequencies, build
    python3 tools/build_dict.py --input cedict.txt  # build from a local file (one of the two is required)
    python3 tools/build_dict.py --sentence-line     # only recompute meta.sentence_lines of the built database
    python3 tools/build_dict.py --query 天气         # look up in the built database

Output schema is specs/001-screenshot-translate-and-capture/data-model.md.
CC-CEDICT is CC BY-SA 4.0; word frequencies come from jieba's dict.txt (MIT);
HSK 3.0 levels come from ivankra/hsk30 (MIT); the example-sentence line is drawn from Tatoeba (CC BY 2.0 FR,
tools/rime_corpus.py); character parts come from cjk-decomp (Apache-2.0) and Unicode's equivalent-ideograph data (tools/build_characters.py). See docs/LICENSES.md.
"""
import argparse
import csv
import datetime
import gzip
import json
import re
import sqlite3
import subprocess
import sys
import tempfile
import unicodedata
import urllib.request
from pathlib import Path

import build_characters

ROOT = Path(__file__).resolve().parent.parent
PACKAGE = ROOT / "Packages/LiteracyKit"
OUT = ROOT / "Packages/LiteracyKit/Sources/LiteracyDictionary/Resources/cedict.sqlite"
CACHE = ROOT / "tools/.cache/cedict_1_0_ts_utf-8_mdbg.txt"
FREQ_CACHE = ROOT / "tools/.cache/jieba_dict.txt"
FREQ_URL = "https://raw.githubusercontent.com/fxsjy/jieba/master/jieba/dict.txt"
LEVEL_CACHE = ROOT / "tools/.cache/hsk30-expanded.csv"
THEMES = ROOT / "tools/themes/zh-Hans.tsv"
LEVEL_URL = "https://raw.githubusercontent.com/ivankra/hsk30/master/hsk30-expanded.csv"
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
    # The mark goes on a or e; in 'ou' on the o; otherwise on the last vowel.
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


# A sense that only points to another entry gives no meaning.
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


def load_levels(path: Path):
    """hsk30-expanded.csv: Simplified and Level ('1'-'6', or '7-9', stored as 7). A word listed at
    two levels keeps the lower."""
    levels = {}
    with open(path, encoding="utf-8", newline="") as f:
        for row in csv.DictReader(f):
            level = int(row["Level"].split("-")[0])
            word = row["Simplified"]
            levels[word] = min(level, levels.get(word, level))
    return levels


def load_themes(path: Path):
    """themes TSV: theme and word columns (a header row). Returns (theme, word) pairs, in file order."""
    with open(path, encoding="utf-8", newline="") as f:
        return [(row["theme"], row["word"]) for row in csv.DictReader(f, delimiter="\t")]


def build(lines, out: Path, frequencies=None, levels=None, themes=None):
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
            sense_count INTEGER NOT NULL DEFAULT 0,
            hsk_level INTEGER
        );
        -- One row per sense; exact, prefix and whole-word (stemmed: "eating" finds "eat") search all use it.
        CREATE VIRTUAL TABLE sense_fts USING fts5(
            sense, entry_id UNINDEXED, tokenize='porter unicode61', columnsize=0);
        CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT);
    """)
    release, rows = None, []
    for rel, row in parse(lines):
        release = release or rel
        rows.append(row)
    frequencies = frequencies or {}
    levels = levels or {}
    themes = themes or []
    for row in rows:
        entry_senses = senses(json.loads(row[4]))
        cursor = db.execute(
            "INSERT INTO entries(simplified, traditional, pinyin, pinyin_plain, definitions, frequency, sense_count, hsk_level)"
            " VALUES (?,?,?,?,?,?,?,?)",
            row + (frequencies.get(row[0], 0), len(entry_senses), levels.get(row[0])),
        )
        db.executemany("INSERT INTO sense_fts(sense, entry_id) VALUES (?,?)",
                       [(sense, cursor.lastrowid) for sense in entry_senses])
    unmatched = set(levels) - {row[0] for row in rows}
    print(f"{len(unmatched)} of {len(levels)} level-list words are not in the dictionary")
    db.execute("CREATE INDEX entries_simplified ON entries(simplified)")
    # Rows keep the file's order, so the theme names come back in it too.
    db.execute("CREATE TABLE themes(theme TEXT NOT NULL, word TEXT NOT NULL)")
    db.executemany("INSERT INTO themes VALUES (?,?)", themes)
    db.execute("CREATE INDEX themes_word ON themes(word)")
    lacking = {word for _, word in themes} - {row[0] for row in rows}
    print(f"{len(lacking)} of {len({word for _, word in themes})} theme-list words are not in the dictionary")
    db.executemany("INSERT INTO meta VALUES (?,?)", [
        ("cedict_release", release or "unknown"),
        ("build_date", datetime.date.today().isoformat()),
        ("entry_count", str(len(rows))),
        ("frequency_source", "jieba dict.txt" if frequencies else "none"),
        ("level_source", "hsk30 (ivankra/hsk30)" if levels else "none"),
        ("theme_source", "tools/themes/zh-Hans.tsv (ours)" if themes else "none"),
    ])
    db.commit()
    db.close()
    write_word_order(out)
    return len(rows), release


def write_word_order(dictionary: Path):
    """(Re)writes `word_order(rank, word)`: every word with a level or a frequency, once, lowest HSK level first
    (a word with no level after the highest), then most common, then dictionary order (research R3, specs/017-daily-word).
    The level of a word is its lowest, as the kit's `levels(for:)` reads it, so practice's new-word order and this
    one agree on levels. Runs after every build and on its own (--word-order) for a dictionary whose source is gone."""
    db = sqlite3.connect(dictionary)
    db.execute("DROP TABLE IF EXISTS word_order")
    db.execute("CREATE TABLE word_order(rank INTEGER PRIMARY KEY, word TEXT NOT NULL)")
    db.execute("""
        INSERT INTO word_order(word)
        SELECT simplified FROM entries WHERE hsk_level IS NOT NULL OR frequency > 0 GROUP BY simplified
        ORDER BY COALESCE(MIN(hsk_level), 99), MAX(frequency) DESC, MIN(id)
    """)
    count = db.execute("SELECT COUNT(*) FROM word_order").fetchone()[0]
    db.commit()
    db.execute("VACUUM")
    db.close()
    print(f"word_order: {count} words, {dictionary.stat().st_size / 1024 / 1024:.2f} MiB file")


SENTENCE_LINE_SECONDS = 600  # one `swift run` (a release build the first time) never runs longer


def sentence_line_tool(dictionary: Path, corpus: Path) -> list:
    """The pass lines (one per word count) the kit's `sentence-line` tool computes over the corpus file (one
    sentence per line), scored by the kit's own scorer with `dictionary`'s frequencies."""
    try:
        done = subprocess.run(["swift", "run", "-c", "release", "--package-path", str(PACKAGE), "sentence-line",
                               str(dictionary), str(corpus)],
                              check=True, stdout=subprocess.PIPE, text=True, timeout=SENTENCE_LINE_SECONDS)
    except subprocess.TimeoutExpired:
        sys.exit(f"sentence-line timed out after {SENTENCE_LINE_SECONDS} s")
    return json.loads(done.stdout.strip().splitlines()[-1])


def write_sentence_line(dictionary: Path, sentences, tool=sentence_line_tool):
    """Stores meta.sentence_lines: a JSON array, entry n - 1 being what an ordinary corpus sentence of n words
    scores in 95% of cases (research R8, specs/011-word-practice). The scorer is the kit's (a Python copy would drift), so `tool` runs it. The
    dictionary's own frequencies score the sentences, so this runs after every build and on its own after a
    scorer change (--sentence-line)."""
    with tempfile.TemporaryDirectory() as folder:
        corpus = Path(folder) / "sentences.txt"
        corpus.write_text("".join(f"{s}\n" for s in sentences), encoding="utf-8")
        lines = tool(dictionary, corpus)
    db = sqlite3.connect(dictionary)
    db.execute("INSERT OR REPLACE INTO meta VALUES ('sentence_lines', ?)", (json.dumps(lines),))
    db.commit()
    db.close()
    print(f"sentence_lines for 1 to {len(lines)} words from {len(sentences)} corpus sentences")


def download() -> Path:
    CACHE.parent.mkdir(parents=True, exist_ok=True)
    with urllib.request.urlopen(CEDICT_URL) as r:
        CACHE.write_bytes(gzip.decompress(r.read()))
    return CACHE


def download_frequencies() -> Path:
    FREQ_CACHE.parent.mkdir(parents=True, exist_ok=True)
    with urllib.request.urlopen(FREQ_URL, timeout=60) as r:
        FREQ_CACHE.write_bytes(r.read())
    return FREQ_CACHE


def download_levels() -> Path:
    LEVEL_CACHE.parent.mkdir(parents=True, exist_ok=True)
    with urllib.request.urlopen(LEVEL_URL, timeout=60) as r:
        LEVEL_CACHE.write_bytes(r.read())
    return LEVEL_CACHE


def write_characters(dictionary: Path, fetch: bool):
    try:
        if fetch:
            build_characters.download()
        equivalents = build_characters.parse_equivalents(build_characters.load(
            build_characters.EQUIVALENT_CACHE, build_characters.EQUIVALENT_LOCK))
        names = build_characters.parse_names(build_characters.load(build_characters.NAMES_CACHE, build_characters.NAMES_LOCK))
        build_characters.write(dictionary, build_characters.load(), equivalents,
                               build_characters.stand_ins(equivalents, names),
                               build_characters.radical_names(equivalents, names))
    except build_characters.DecompUnavailable as e:
        sys.exit(str(e))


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
    ap.add_argument("--sentence-line", action="store_true",
                    help="only recompute meta.sentence_lines of the existing --output file")
    ap.add_argument("--word-order", action="store_true",
                    help="only rewrite word_order of the existing --output file")
    ap.add_argument("--characters", action="store_true",
                    help="only rewrite the characters and parts tables of the existing --output file (tools/build_characters.py)")
    ap.add_argument("--download-decomp", action="store_true", help="with --characters: fetch the pinned cjk-decomp first")
    args = ap.parse_args()
    if args.query:
        return query(args.query)
    if args.word_order:
        return write_word_order(args.output)
    if args.characters:
        return write_characters(args.output, args.download_decomp)
    if args.sentence_line:
        import rime_corpus  # the corpus is Tatoeba, pinned by tools/corpus.lock
        return write_sentence_line(args.output, rime_corpus.sentences())
    # No implicit cache: a leftover download from an older release once replaced the shipped dictionary without notice.
    if not (args.download or args.input):
        sys.exit("no source: pass --download (latest CC-CEDICT) or --input FILE")
    src = download() if args.download else args.input
    if not src.exists():
        sys.exit(f"no input: {src}")
    if args.download or not FREQ_CACHE.exists():
        download_frequencies()
    if args.download or not LEVEL_CACHE.exists():
        download_levels()
    with open(src, encoding="utf-8") as f:
        n, release = build(f, args.output, load_frequencies(FREQ_CACHE), load_levels(LEVEL_CACHE),
                          load_themes(THEMES))
    import rime_corpus
    write_sentence_line(args.output, rime_corpus.sentences())
    write_characters(args.output, args.download or not build_characters.CACHE.exists())
    size = args.output.stat().st_size / 1024 / 1024
    print(f"wrote {args.output} — {n} entries, release {release}, {size:.1f} MiB")


if __name__ == "__main__":
    main()
