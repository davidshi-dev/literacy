#!/usr/bin/env python3
"""Builds the grammar model for the keyboard's pinyin typing.

A character n-gram model (n = 2..4, plus a sentence-end marker) counted over Tatoeba's Mandarin
sentences (CC BY 2.0 FR), made simplified by OpenCC (rime_corpus.converter), in the format librime's octagram plugin reads.
The corpus is read by rime_corpus.py, which also says where to get it.

    python3 tools/build_rime_grammar.py

The committed keyboard files (RimeEngine/Resources/rime/*, zh-hans-literacy.gram) predate the OpenCC corpus: they were
built from the old character-table corpus until a separate, measured keyboard unit rebuilds them.
"""
import argparse
import collections
import subprocess
from pathlib import Path

import rime_corpus

ROOT = Path(__file__).resolve().parent.parent
PACKAGE = ROOT / "Packages" / "LiteracyKit"
CACHE = ROOT / "tools" / ".cache"
INSTALL = PACKAGE / "Sources" / "RimeEngine" / "Resources" / "rime"
DARTS = CACHE / "darts.h"
DARTS_URL = "https://raw.githubusercontent.com/s-yata/darts-clone/master/include/darts.h"
LANGUAGE = "zh-hans-literacy"
MAX_N = 4  # collocation_max_length in the schema


def count(minimum, sentences):
    counts = collections.Counter()
    for runs in sentences:
        for run in runs:
            for n in range(2, MAX_N + 1):
                for i in range(len(run) - n + 1):
                    counts[run[i:i + n]] += 1
            for k in range(1, MAX_N):  # a run ends here
                if len(run) >= k:
                    counts[run[-k:] + "$"] += 1
    kept = {gram: c for gram, c in counts.items() if c >= minimum}
    print(f"{len(sentences)} sentences, {len(counts)} n-grams, {len(kept)} kept (count >= {minimum})")
    return kept


def build(counts, path):
    if not DARTS.exists():
        subprocess.run(["curl", "-sfL", "--max-time", "60", "-o", str(DARTS), DARTS_URL], check=True)
    tool = CACHE / "build_gram"
    subprocess.run(["xcrun", "clang++", "-std=c++17", "-O2", "-I", str(CACHE), "-o", str(tool),
                    str(ROOT / "tools" / "rime-gram" / "build_gram.cc")], check=True)
    path.parent.mkdir(parents=True, exist_ok=True)
    payload = "".join(f"{gram} {c}\n" for gram, c in sorted(counts.items()))
    subprocess.run([str(tool), str(path)], input=payload.encode(), check=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--min-count", type=int, default=1)
    args = ap.parse_args()
    build(count(args.min_count, rime_corpus.sentence_runs()), INSTALL / f"{LANGUAGE}.gram")


if __name__ == "__main__":
    main()
