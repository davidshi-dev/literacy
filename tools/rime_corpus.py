"""The sentence corpus behind the keyboard's pinyin typing (Tatoeba Mandarin, CC BY 2.0 FR).

Shared by build_rime_grammar.py (n-gram counts) and build_rime_dict.py (which rare dictionary words have
evidence). Sentences that are test sentences (the sentence test set) are left out so the tests measure the
model, not memory.

    curl -L https://downloads.tatoeba.org/exports/per_language/cmn/cmn_sentences.tsv.bz2 | bunzip2 > tools/.cache/corpora/cmn.tsv
"""
import re
import sqlite3
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PACKAGE = ROOT / "Packages" / "LiteracyKit"
DICTIONARY = PACKAGE / "Sources" / "LiteracyDictionary" / "Resources" / "cedict.sqlite"
CORPUS = ROOT / "tools" / ".cache" / "corpora" / "cmn.tsv"
HELD_OUT = PACKAGE / "Tests" / "RimeEngineTests" / "Fixtures" / "sentences.tsv"

HAN_RUN = re.compile(r"[一-鿿]+")


def simplifier():
    """Traditional → simplified, from CC-CEDICT's one-character entries."""
    db = sqlite3.connect(DICTIONARY)
    return {t: s for s, t in db.execute("SELECT simplified, traditional FROM entries WHERE length(simplified) = 1")
            if t != s}


def held_out():
    return {line.split("\t")[1].strip() for line in HELD_OUT.read_text().splitlines()}


def sentence_runs():
    """One list of simplified Han runs per corpus sentence, test sentences left out."""
    to_simplified = simplifier()
    skip = held_out()
    out = []
    for line in CORPUS.read_text().splitlines():
        text = "".join(to_simplified.get(c, c) for c in line.split("\t")[-1])
        runs = HAN_RUN.findall(text)
        if "".join(runs) in skip or any(run in skip for run in runs):
            continue
        out.append(runs)
    return out
