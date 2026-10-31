#!/usr/bin/env python3
"""Build LiteracyKit's bundled sentence bank (sentences.sqlite) from Tatoeba Mandarin (CC BY 2.0 FR).

    python3 tools/build_sentences.py     # needs the built cedict.sqlite (with meta.sentence_lines)

The bank holds the corpus sentences that pass the dictionary's pass line, scored by the kit's own scorer (the
`sentence-line` tool's `bank` mode, which first cuts a row of several sentences with the kit's own split), each with
its Tatoeba id so a per-sentence credit link needs no rebuild. A text is kept once, so a rotation cannot show one twice.
Table: sentences(n INTEGER PRIMARY KEY, id INTEGER, text TEXT, score REAL): n numbers the sentences from 1 (it is the key
sentence_words uses); the sentences cut from one row share its id.
Table: sentence_words(word TEXT, n INTEGER) WITHOUT ROWID, primary key (word, n): each Han word the
kit's segmenter (the `sentence-line words` tool, through rime_corpus.segment_tool) cuts out of a sentence, with that
sentence's n, so the kit's lookup of a word is one indexed query and never segments (a character that sits
inside longer words, such as 什, would otherwise match thousands of rows).
See docs/LICENSES.md and specs/011-word-practice/research.md R10.
"""
import sqlite3
import subprocess
import sys
import tempfile
from pathlib import Path

import build_dict
import rime_corpus

OUT = build_dict.OUT.with_name("sentences.sqlite")


def bank_tool(dictionary: Path, corpus: Path) -> list:
    """[(id, score, sentence)] for the sentences the kit judges good, cut from the lines of `corpus` ("id<TAB>text"),
    scored with `dictionary`."""
    try:
        done = subprocess.run(["swift", "run", "-c", "release", "--package-path", str(build_dict.PACKAGE), "sentence-line",
                               "bank", str(dictionary), str(corpus)],
                              check=True, stdout=subprocess.PIPE, text=True, timeout=build_dict.SENTENCE_LINE_SECONDS)
    except subprocess.TimeoutExpired:
        sys.exit(f"sentence-line bank timed out after {build_dict.SENTENCE_LINE_SECONDS} s")
    return [(i, float(score), text) for i, score, text in (line.split("\t", 2) for line in done.stdout.splitlines() if line)]


def build(dictionary: Path, rows, output: Path, tool=bank_tool, segment=rime_corpus.segment_tool):
    """Writes `output` with the sentences (first of each text) that `tool` passes from `rows` ((id, text) pairs), and
    the Han words `segment` (as rime_corpus.segment_tool) cuts out of each."""
    with tempfile.TemporaryDirectory() as folder:
        corpus = Path(folder) / "sentences.tsv"
        corpus.write_text("".join(f"{i}\t{t}\n" for i, t in rows), encoding="utf-8")
        passed = tool(dictionary, corpus)
    unknown = {i for i, _, _ in passed} - {i for i, _ in rows}
    if unknown:
        sys.exit(f"sentence-line returned ids not in the corpus: {sorted(unknown)[:5]}")
    first = {}
    for i, score, text in passed:
        first.setdefault(text, (int(i), score))
    output.unlink(missing_ok=True)
    db = sqlite3.connect(output)
    db.execute("CREATE TABLE sentences (n INTEGER PRIMARY KEY, id INTEGER NOT NULL, text TEXT NOT NULL, score REAL NOT NULL)")
    db.executemany("INSERT INTO sentences (id, text, score) VALUES (?, ?, ?)", ((i, text, score) for text, (i, score) in first.items()))
    db.execute("CREATE TABLE sentence_words (word TEXT NOT NULL, n INTEGER NOT NULL, PRIMARY KEY (word, n)) WITHOUT ROWID")
    texts = list(first)
    pairs = {(word, n) for n, words in enumerate(segment(dictionary, texts), start=1) for word in words
             if rime_corpus.HAN_RUN.fullmatch(word)}
    db.executemany("INSERT INTO sentence_words VALUES (?, ?)", sorted(pairs))
    db.commit()
    db.execute("VACUUM")
    db.close()
    print(f"wrote {output}: {len(first)} sentences from {len(rows)} corpus rows, {len(pairs)} word entries, "
          f"{output.stat().st_size / 1024 / 1024:.2f} MiB")


def main():
    build(build_dict.OUT, rime_corpus.sentence_rows(), OUT)


if __name__ == "__main__":
    main()
