#!/usr/bin/env python3
"""Builds the grammar model for the keyboard's pinyin typing (004-keyboard-translate-and-capture SC-016).

A character n-gram model (n = 2..4, plus a sentence-end marker) counted over Tatoeba's Mandarin
sentences (CC BY 2.0 FR), made simplified with CC-CEDICT's own character pairs, in the format
librime's octagram plugin reads. Sentences that are test sentences (the SC-016 set) are left out so the
test measures the model, not memory.

    curl -L https://downloads.tatoeba.org/exports/per_language/cmn/cmn_sentences.tsv.bz2 | bunzip2 > tools/.cache/corpora/cmn.tsv
    python3 tools/build_rime_grammar.py
"""
import argparse
import collections
import re
import sqlite3
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PACKAGE = ROOT / "Packages" / "LiteracyKit"
DICTIONARY = PACKAGE / "Sources" / "LiteracyDictionary" / "Resources" / "cedict.sqlite"
CORPUS = ROOT / "tools" / ".cache" / "corpora" / "cmn.tsv"
HELD_OUT = PACKAGE / "Tests" / "RimeEngineTests" / "Fixtures" / "sentences.tsv"
CACHE = ROOT / "tools" / ".cache"
INSTALL = PACKAGE / "Sources" / "RimeEngine" / "Resources" / "rime"
DARTS = CACHE / "darts.h"
DARTS_URL = "https://raw.githubusercontent.com/s-yata/darts-clone/master/include/darts.h"
LANGUAGE = "zh-hans-literacy"
MAX_N = 4  # collocation_max_length in the schema

HAN_RUN = re.compile(r"[一-鿿]+")


def simplifier():
    """Traditional → simplified, from CC-CEDICT's one-character entries."""
    db = sqlite3.connect(DICTIONARY)
    return {t: s for s, t in db.execute("SELECT simplified, traditional FROM entries WHERE length(simplified) = 1")
            if t != s}


def held_out():
    return {line.split("\t")[1].strip() for line in HELD_OUT.read_text().splitlines()}


def count(minimum):
    to_simplified = simplifier()
    skip = held_out()
    counts = collections.Counter()
    sentences = 0
    for line in CORPUS.read_text().splitlines():
        text = line.split("\t")[-1]
        text = "".join(to_simplified.get(c, c) for c in text)
        runs = HAN_RUN.findall(text)
        if "".join(runs) in skip or any(run in skip for run in runs):
            continue
        sentences += 1
        for run in runs:
            for n in range(2, MAX_N + 1):
                for i in range(len(run) - n + 1):
                    counts[run[i:i + n]] += 1
            for k in range(1, MAX_N):  # a run ends here
                if len(run) >= k:
                    counts[run[-k:] + "$"] += 1
    kept = {gram: c for gram, c in counts.items() if c >= minimum}
    print(f"{sentences} sentences, {len(counts)} n-grams, {len(kept)} kept (count >= {minimum})")
    return kept


def build(counts):
    if not DARTS.exists():
        subprocess.run(["curl", "-sL", "-o", str(DARTS), DARTS_URL], check=True)
    tool = CACHE / "build_gram"
    subprocess.run(["xcrun", "clang++", "-std=c++17", "-O2", "-I", str(CACHE), "-o", str(tool),
                    str(ROOT / "tools" / "rime-gram" / "build_gram.cc")], check=True)
    INSTALL.mkdir(parents=True, exist_ok=True)
    payload = "".join(f"{gram} {c}\n" for gram, c in sorted(counts.items()))
    subprocess.run([str(tool), str(INSTALL / f"{LANGUAGE}.gram")], input=payload.encode(), check=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--min-count", type=int, default=1)
    args = ap.parse_args()
    build(count(args.min_count))


if __name__ == "__main__":
    main()
