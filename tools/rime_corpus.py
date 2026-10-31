"""The sentence corpus behind the keyboard's pinyin typing and the example sentences (Tatoeba Mandarin, CC BY 2.0 FR).

Read by build_rime_grammar.py (n-gram counts), build_rime_dict.py (the weight fit) and build_dict.py (the
example-sentence line). Everything the quality
tests type is held out so they measure the model, not memory: a sentence that is a test sentence or a test word,
and any sentence that contains a test phrase (research R27).

The corpus is downloaded on first use into the gitignored cache, with a time limit, by fetch(). That is the one place
that downloads it: the builds call it through sentence_runs(), and tools/test.sh runs
`python3 tools/rime_corpus.py` before the unit tests. LITERACY_CORPUS_URL overrides the address (a test of the
offline case points it somewhere unreachable).
"""
import functools
import os
import re
import sqlite3
import tempfile
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PACKAGE = ROOT / "Packages" / "LiteracyKit"
CORPUS = ROOT / "tools" / ".cache" / "corpora" / "cmn.tsv"
URL = "https://downloads.tatoeba.org/exports/per_language/cmn/cmn_sentences.tsv.bz2"
DOWNLOAD_SECONDS = 120
OPENCC = "opencc==1.4.2"  # Apache-2.0; build-time only, never shipped
OPENCC_FOLDER = ROOT / "tools" / ".cache" / "py"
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


def converter():
    """Traditional → simplified by OpenCC's `t2s` (phrase-aware: 什麽 → 什么, 於 → 于, 後 → 后, but 著名 stays), an
    object with convert(text). A build-time tool only, pinned as OPENCC and installed into OPENCC_FOLDER by
    `python3 tools/rime_corpus.py` (research R10, docs/LICENSES.md). Text that is already simplified comes back as it was."""
    if str(OPENCC_FOLDER) not in sys.path:
        sys.path.insert(0, str(OPENCC_FOLDER))
    try:
        import opencc
    except ImportError:
        raise CorpusUnavailable(f"OpenCC is not installed: run python3 {Path(__file__).relative_to(ROOT)}") from None
    return opencc.OpenCC("t2s")


def install_converter():
    """Installs the pinned OpenCC into OPENCC_FOLDER (at most DOWNLOAD_SECONDS) when it is not importable."""
    try:
        converter()
        return
    except CorpusUnavailable:
        pass
    try:
        done = subprocess.run([sys.executable, "-m", "pip", "install", "--quiet", "--target", str(OPENCC_FOLDER), OPENCC],
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=DOWNLOAD_SECONDS)
    except subprocess.TimeoutExpired:
        raise CorpusUnavailable(f"installing {OPENCC} timed out") from None
    if done.returncode != 0:
        raise CorpusUnavailable(f"installing {OPENCC} failed: {done.stderr.decode().strip()}")
    converter()


def fixture(name):
    return {line.split("\t")[1].strip() for line in (FIXTURES / f"{name}.tsv").read_text().splitlines()}


def held_out():
    """(texts a sentence may not equal, phrases a sentence may not contain)."""
    return fixture("sentences") | fixture("words"), fixture("phrases")


FIT_EVERY = 10  # every 10th training sentence is the fit split (see fit_split)


SEGMENT_SECONDS = 600


def segment_tool(dictionary, lines):
    """The words of each of `lines`, as the kit's segmenter (its `sentence-line words` tool) cuts them."""
    with tempfile.TemporaryDirectory() as folder:
        file = Path(folder) / "lines.txt"
        file.write_text("".join(f"{line}\n" for line in lines), encoding="utf-8")
        try:
            done = subprocess.run(["swift", "run", "-c", "release", "--package-path", str(PACKAGE), "sentence-line", "words",
                                   str(dictionary), str(file)],
                                  check=True, stdout=subprocess.PIPE, text=True, timeout=SEGMENT_SECONDS)
        except subprocess.TimeoutExpired:
            sys.exit(f"sentence-line words timed out after {SEGMENT_SECONDS} s")
    words = [row.split("\t") for row in done.stdout.split("\n")[:len(lines)]]
    if len(words) != len(lines):
        sys.exit("sentence-line words returned a different number of lines")
    return words


def traditional_forms(dictionary):
    """The CC-CEDICT traditional forms whose simplified form differs (看著 → 看着, 牠 → 它, 於 → 于)."""
    db = sqlite3.connect(dictionary)
    try:
        return {row[0] for row in db.execute("SELECT traditional FROM entries WHERE traditional != simplified")}
    finally:
        db.close()


@functools.lru_cache(maxsize=None)
def sentence_rows(dictionary=None, segment=segment_tool):
    """(Tatoeba id, simplified text) of each corpus sentence, test sentences left out. A line OpenCC changed is dropped
    when the kit's segmenter cuts a traditional form of the dictionary out of it (t2s leaves 著 for 着, 牠 and 於 in
    places), so it cannot be trusted as simplified. A line Tatoeba already had in simplified is kept as it was."""
    import build_dict
    fetch()
    dictionary = dictionary or build_dict.OUT
    to_simplified = converter().convert
    skip, phrases = held_out()
    out, changed = [], []
    for line in CORPUS.read_text().splitlines():
        fields = line.split("\t")
        text = to_simplified(fields[-1])
        runs = HAN_RUN.findall(text)
        if "".join(runs) in skip or any(run in skip or any(p in run for p in phrases) for run in runs):
            continue
        out.append((fields[0], text))
        changed.append(text != fields[-1])
    converted = [i for i, c in enumerate(changed) if c]
    traditional = traditional_forms(dictionary)
    dropped = {i for i, words in zip(converted, segment(dictionary, [out[i][1] for i in converted]))
               if traditional.intersection(words)}
    return [row for i, row in enumerate(out) if i not in dropped]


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
        install_converter()
    except CorpusUnavailable as reason:
        print(f"corpus unavailable: {reason}", file=sys.stderr)
        sys.exit(1)
    print(f"corpus ready: {CORPUS}; converter ready: {OPENCC}")
