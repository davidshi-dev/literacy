#!/usr/bin/env python3
"""Build LiteracyKit's bundled sentence bank (sentences.sqlite) from Tatoeba Mandarin (CC BY 2.0 FR).

    python3 tools/build_sentences.py     # needs the built cedict.sqlite (with meta.sentence_lines)

The bank holds the corpus sentences that pass the dictionary's pass line, scored by the kit's own scorer (the
`sentence-line` tool's `bank` mode), each with its Tatoeba id so a per-sentence credit link needs no rebuild.
Table: sentences(id INTEGER PRIMARY KEY, text TEXT, score REAL). See docs/LICENSES.md and
specs/011-word-practice/research.md R10.
"""
import sqlite3
import subprocess
import sys
import tempfile
from pathlib import Path

import build_dict

OUT = build_dict.OUT.with_name("sentences.sqlite")


def bank_tool(dictionary: Path, corpus: Path) -> dict:
    """{id: score} of the lines of `corpus` ("id<TAB>text") that the kit judges good, scored with `dictionary`."""
    try:
        done = subprocess.run(["swift", "run", "-c", "release", "--package-path", str(build_dict.PACKAGE), "sentence-line",
                               "bank", str(dictionary), str(corpus)],
                              check=True, stdout=subprocess.PIPE, text=True, timeout=build_dict.SENTENCE_LINE_SECONDS)
    except subprocess.TimeoutExpired:
        sys.exit(f"sentence-line bank timed out after {build_dict.SENTENCE_LINE_SECONDS} s")
    return {i: float(score) for i, score in (line.split("\t") for line in done.stdout.splitlines() if line)}


def build(dictionary: Path, rows, output: Path, tool=bank_tool):
    """Writes `output` with the rows ((id, text) pairs) that `tool` passes."""
    with tempfile.TemporaryDirectory() as folder:
        corpus = Path(folder) / "sentences.tsv"
        corpus.write_text("".join(f"{i}\t{t}\n" for i, t in rows), encoding="utf-8")
        scores = tool(dictionary, corpus)
    texts = dict(rows)
    unknown = set(scores) - set(texts)
    if unknown:
        sys.exit(f"sentence-line returned ids not in the corpus: {sorted(unknown)[:5]}")
    output.unlink(missing_ok=True)
    db = sqlite3.connect(output)
    db.execute("CREATE TABLE sentences (id INTEGER PRIMARY KEY, text TEXT NOT NULL, score REAL NOT NULL)")
    db.executemany("INSERT INTO sentences VALUES (?, ?, ?)",
                   ((int(i), texts[i], score) for i, score in scores.items()))
    db.commit()
    db.execute("VACUUM")
    db.close()
    print(f"wrote {output}: {len(scores)} of {len(rows)} corpus sentences, {output.stat().st_size / 1024 / 1024:.2f} MiB")


def main():
    import rime_corpus  # the corpus is Tatoeba, downloaded on first use
    build(build_dict.OUT, rime_corpus.sentence_rows(), OUT)


if __name__ == "__main__":
    main()
