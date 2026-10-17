"""The sentence corpus behind the keyboard's pinyin typing (Tatoeba Mandarin, CC BY 2.0 FR).

Read by build_rime_grammar.py (n-gram counts). Sentences that are test sentences (the sentence test set) are left out so the tests measure the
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
    """Traditional → simplified, from CC-CEDICT's one-character entries. A character that is itself a
    simplified form is left alone (CC-CEDICT also lists 么 as the traditional form of 幺, but 么 is what 什么 is written with)."""
    db = sqlite3.connect(DICTIONARY)
    rows = db.execute("SELECT simplified, traditional FROM entries WHERE length(simplified) = 1").fetchall()
    db.close()
    simplified = {s for s, _ in rows}
    return {t: s for s, t in rows if t != s and t not in simplified}


def held_out():
    return {line.split("\t")[1].strip() for line in HELD_OUT.read_text().splitlines()}


FIT_EVERY = 10  # every 10th training sentence is the fit split (see fit_split)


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


def fit_split(sentences):
    """(rest, fit): every FIT_EVERY-th training sentence is set aside. The weight fit (build_rime_dict.py)
    scores on `fit` against a grammar model counted over `rest` only, so the model has not seen what it is scored on."""
    fit = sentences[::FIT_EVERY]
    rest = [s for i, s in enumerate(sentences) if i % FIT_EVERY]
    return rest, fit
