"""The sentence corpus behind the keyboard's pinyin typing and the example sentences (Tatoeba Mandarin, CC BY 2.0 FR).

Read by build_rime_grammar.py (n-gram counts), build_rime_dict.py (the weight fit) and build_dict.py (the
example-sentence line). Everything the quality
tests type is held out so they measure the model, not memory: a sentence that is a test sentence or a test word,
and any sentence that contains a test phrase (research R27).

The corpus is pinned. Tatoeba serves only its latest export, which changes daily, and the shipped keyboard files, pass
lines and sentence bank were built from one export, so tools/corpus.lock holds that export's sha256 and line count. fetch() is
the one place that reads the cache: every build goes through it (sentence_rows()) and refuses a cache that is missing or
differs from the lock, saying how to change it. `python3 tools/rime_corpus.py` checks it (tools/test.sh runs it before the unit
tests and fails the unit run with that message: a gate cannot pass on a corpus it did not check). Changing the corpus is a manual
procedure (docs/testing.md); `--write-lock` is its lock step.
"""
import functools
import hashlib
import importlib
import json
import re
import sqlite3
import tempfile
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PACKAGE = ROOT / "Packages" / "LiteracyKit"
CORPUS = ROOT / "tools" / ".cache" / "corpora" / "cmn.tsv"
LOCK = ROOT / "tools" / "corpus.lock"
DOWNLOAD_SECONDS = 120
OPENCC = "opencc==1.4.2"  # Apache-2.0; build-time only, never shipped
OPENCC_FOLDER = ROOT / "tools" / ".cache" / "py"
FIXTURES = PACKAGE / "Tests" / "RimeEngineTests" / "Fixtures"

# Exit codes of `python3 tools/rime_corpus.py`: 1 is a corpus that is not the pinned export. These two are for what is missing.
MISSING_CORPUS, MISSING_OPENCC = 3, 4

HAN_RUN = re.compile(r"[一-鿿]+")


class CorpusUnavailable(Exception):
    pass


class CorpusMissing(CorpusUnavailable):
    """The cached corpus is not there (a worktree never links tools/.cache). A stale one is a plain CorpusUnavailable."""


class ConverterUnavailable(CorpusUnavailable):
    """OpenCC is not installed and could not be."""


def describe(data):
    """{"sha256", "lines"} of the bytes of a corpus export."""
    return {"sha256": hashlib.sha256(data).hexdigest(), "lines": data.count(b"\n")}


def check():
    """Raises CorpusUnavailable, saying how to change it, unless CORPUS is the export tools/corpus.lock names."""
    where = CORPUS.relative_to(ROOT) if CORPUS.is_relative_to(ROOT) else CORPUS
    how = "Copy that export from a checkout that has it, or change the corpus deliberately (docs/testing.md, \"The Tatoeba corpus is pinned\")."
    try:
        locked = json.loads(LOCK.read_text())
    except (OSError, ValueError):
        raise CorpusUnavailable(f"{LOCK.name} is missing or unreadable. {how}") from None
    want = f"sha256 {locked['sha256'][:12]}…, {locked['lines']:,} lines"
    if not CORPUS.exists():
        raise CorpusMissing(f"{where} is missing; {LOCK.name} names the export it must be ({want}), and Tatoeba serves only its latest. {how}")
    have = describe(CORPUS.read_bytes())
    if have["sha256"] != locked["sha256"]:
        raise CorpusUnavailable(f"{where} is not the export the shipped files were built from. {LOCK.name}: {want}; the cache: "
                                f"sha256 {have['sha256'][:12]}…, {have['lines']:,} lines. {how}")


def fetch():
    """Makes sure CORPUS is the locked export. Raises CorpusUnavailable with the reason when it is not."""
    check()


def write_lock():
    """Writes the lock from the cache: the last manual step of changing the corpus (docs/testing.md)."""
    LOCK.write_text(json.dumps(describe(CORPUS.read_bytes()), indent=2) + "\n")


def converter():
    """Traditional → simplified by OpenCC's `t2s` (phrase-aware: 什麽 → 什么, 於 → 于, 後 → 后, but 著名 stays), an
    object with convert(text). A build-time tool only, pinned as OPENCC and installed into OPENCC_FOLDER by
    `python3 tools/rime_corpus.py` (research R10, docs/LICENSES.md). Text that is already simplified comes back as it was."""
    if str(OPENCC_FOLDER) not in sys.path:
        sys.path.insert(0, str(OPENCC_FOLDER))
    try:
        import opencc
    except ImportError:
        raise ConverterUnavailable(f"OpenCC is not installed: run python3 {Path(__file__).relative_to(ROOT)}") from None
    return opencc.OpenCC("t2s")


def install_converter():
    """Installs the pinned OpenCC into OPENCC_FOLDER (at most DOWNLOAD_SECONDS) when it is not importable."""
    try:
        converter()
        return
    except ConverterUnavailable:
        pass
    try:
        done = subprocess.run([sys.executable, "-m", "pip", "install", "--quiet", "--target", str(OPENCC_FOLDER), OPENCC],
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=DOWNLOAD_SECONDS)
    except subprocess.TimeoutExpired:
        raise ConverterUnavailable(f"installing {OPENCC} timed out") from None
    if done.returncode != 0:
        raise ConverterUnavailable(f"installing {OPENCC} failed: {done.stderr.decode().strip()}")
    importlib.invalidate_caches()  # the first converter() looked in a folder that was not there yet: Python cached that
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
        if sys.argv[1:] == ["--write-lock"]:
            write_lock()
            print(f"{LOCK.name} written from {CORPUS}")
        elif sys.argv[1:]:
            sys.exit(f"usage: python3 tools/{Path(__file__).name} [--write-lock]")
        missing = None
        try:
            fetch()  # first: a stale corpus fails whatever else is absent
        except CorpusMissing as reason:
            missing = reason
        install_converter()
        if missing:
            raise missing
    except ConverterUnavailable as reason:
        print(f"OpenCC unavailable: {reason}", file=sys.stderr)
        sys.exit(MISSING_OPENCC)
    except CorpusMissing as reason:
        print(f"corpus missing: {reason}", file=sys.stderr)
        sys.exit(MISSING_CORPUS)
    except CorpusUnavailable as reason:
        print(f"corpus stale: {reason}", file=sys.stderr)
        sys.exit(1)
    print(f"corpus ready: {CORPUS}; converter ready: {OPENCC}")
