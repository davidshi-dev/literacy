"""The sentence corpus behind the keyboard's pinyin typing (Tatoeba Mandarin, CC BY 2.0 FR).

Read by build_rime_grammar.py (n-gram counts), build_rime_dict.py (the weight fit) and build_dict.py (the
example-sentence line). Everything the quality
tests type is held out so they measure the model, not memory: a sentence that is a test sentence or a test word,
and any sentence that contains a test phrase (research R27).

The corpus is downloaded on first use into the gitignored cache, with a time limit, by fetch(). That is the one place
that downloads it: the builds call it through sentence_runs(), and tools/test.sh runs
`python3 tools/rime_corpus.py` before the unit tests. LITERACY_CORPUS_URL overrides the address (a test of the
offline case points it somewhere unreachable).
"""
import os
import re
import sqlite3
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PACKAGE = ROOT / "Packages" / "LiteracyKit"
DICTIONARY = PACKAGE / "Sources" / "LiteracyDictionary" / "Resources" / "cedict.sqlite"
CORPUS = ROOT / "tools" / ".cache" / "corpora" / "cmn.tsv"
URL = "https://downloads.tatoeba.org/exports/per_language/cmn/cmn_sentences.tsv.bz2"
DOWNLOAD_SECONDS = 120
FIXTURES = PACKAGE / "Tests" / "RimeEngineTests" / "Fixtures"

HAN_RUN = re.compile(r"[一-鿿]+")


class CorpusUnavailable(Exception):
    pass


def fetch():
    """Makes sure CORPUS exists, downloading it (at most DOWNLOAD_SECONDS) when it does not.
    Raises CorpusUnavailable with the reason when it cannot."""
    if CORPUS.exists():
        return
    url = os.environ.get("LITERACY_CORPUS_URL", URL)
    CORPUS.parent.mkdir(parents=True, exist_ok=True)
    partial = CORPUS.with_name(CORPUS.name + ".part")
    try:
        curl = subprocess.run(["curl", "-fsSL", "--max-time", str(DOWNLOAD_SECONDS), url], stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE, timeout=DOWNLOAD_SECONDS + 10)
        if curl.returncode != 0:
            raise CorpusUnavailable(f"download from {url} failed: {curl.stderr.decode().strip() or curl.returncode}")
        unpacked = subprocess.run(["bunzip2"], input=curl.stdout, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=60)
        if unpacked.returncode != 0 or not unpacked.stdout:
            raise CorpusUnavailable(f"{url} did not give a bzip2 file: {unpacked.stderr.decode().strip()}")
        partial.write_bytes(unpacked.stdout)
        partial.replace(CORPUS)
    except subprocess.TimeoutExpired:
        raise CorpusUnavailable(f"download from {url} timed out") from None
    finally:
        partial.unlink(missing_ok=True)


def simplifier():
    """Traditional → simplified, from CC-CEDICT's one-character entries. A character that is itself a
    simplified form is left alone (CC-CEDICT also lists 么 as the traditional form of 幺, but 么 is what 什么 is written with)."""
    db = sqlite3.connect(DICTIONARY)
    rows = db.execute("SELECT simplified, traditional FROM entries WHERE length(simplified) = 1").fetchall()
    db.close()
    simplified = {s for s, _ in rows}
    return {t: s for s, t in rows if t != s and t not in simplified}


def fixture(name):
    return {line.split("\t")[1].strip() for line in (FIXTURES / f"{name}.tsv").read_text().splitlines()}


def held_out():
    """(texts a sentence may not equal, phrases a sentence may not contain)."""
    return fixture("sentences") | fixture("words"), fixture("phrases")


FIT_EVERY = 10  # every 10th training sentence is the fit split (see fit_split)


def sentence_rows():
    """(Tatoeba id, simplified text) of each corpus sentence, test sentences left out."""
    fetch()
    to_simplified = simplifier()
    skip, phrases = held_out()
    out = []
    for line in CORPUS.read_text().splitlines():
        fields = line.split("\t")
        text = "".join(to_simplified.get(c, c) for c in fields[-1])
        runs = HAN_RUN.findall(text)
        if "".join(runs) in skip or any(run in skip or any(p in run for p in phrases) for run in runs):
            continue
        out.append((fields[0], text))
    return out


def sentences():
    """The simplified text of each corpus sentence, test sentences left out."""
    return [text for _, text in sentence_rows()]


def sentence_runs():
    """One list of simplified Han runs per corpus sentence, test sentences left out."""
    return [HAN_RUN.findall(text) for text in sentences()]


def fit_split(sentences):
    """(rest, fit): every FIT_EVERY-th training sentence is set aside. The weight fit (build_rime_dict.py)
    scores on `fit` against a grammar model counted over `rest` only, so the model has not seen what it is scored on."""
    fit = sentences[::FIT_EVERY]
    rest = [s for i, s in enumerate(sentences) if i % FIT_EVERY]
    return rest, fit


if __name__ == "__main__":
    try:
        fetch()
    except CorpusUnavailable as reason:
        print(f"corpus unavailable: {reason}", file=sys.stderr)
        sys.exit(1)
    print(f"corpus ready: {CORPUS}")
