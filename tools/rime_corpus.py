"""The sentence corpus behind the keyboard's pinyin typing and the example sentences (Tatoeba Mandarin, CC BY 2.0 FR).

Read by build_rime_grammar.py (n-gram counts), build_rime_dict.py (the weight fit) and build_dict.py (the
example-sentence line). Everything the quality
tests type is held out so they measure the model, not memory: a sentence that is a test sentence or a test word,
and any sentence that contains a test phrase (research R27).

The corpus is pinned. Tatoeba serves only its latest export, which changes daily, and the shipped keyboard files, pass
lines and sentence bank were built from one export, so tools/corpus.lock holds that export's sha256 and line count. fetch() is
the one place that reads the cache: every build goes through it (sentence_rows()) and refuses a cache that is missing or
differs from the lock, saying how to refresh. `python3 tools/rime_corpus.py` checks it (tools/test.sh runs it before the unit
tests and fails the unit run with that message: a gate cannot pass on a corpus it did not check); `python3 tools/rime_corpus.py --refresh` is the deliberate way to change
it: it installs the converter, downloads the latest export, rewrites the lock and rebuilds everything that reads the corpus,
and puts the cache and lock back as they were when any of that fails.
"""
import datetime
import functools
import hashlib
import json
import re
import sqlite3
import tempfile
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PACKAGE = ROOT / "Packages" / "LiteracyKit"
CORPUS = ROOT / "tools" / ".cache" / "corpora" / "cmn.tsv"
LOCK = ROOT / "tools" / "corpus.lock"
URL = "https://downloads.tatoeba.org/exports/per_language/cmn/cmn_sentences.tsv.bz2"
DOWNLOAD_SECONDS = 120
OPENCC = "opencc==1.4.2"  # Apache-2.0; build-time only, never shipped
OPENCC_FOLDER = ROOT / "tools" / ".cache" / "py"
FIXTURES = PACKAGE / "Tests" / "RimeEngineTests" / "Fixtures"

HAN_RUN = re.compile(r"[一-鿿]+")


class CorpusUnavailable(Exception):
    pass


REFRESH = f"python3 tools/{Path(__file__).name} --refresh"
REBUILD_SECONDS = 1500  # the whole refresh rebuild never runs longer (bounded runs, CLAUDE.md)
REBUILD = [  # every build that reads the corpus, in the order they depend on each other
    ["tools/build_rime_grammar.py"],
    ["tools/build_dict.py", "--sentence-line"],  # meta.sentence_lines in the shipped cedict.sqlite
    ["tools/build_sentences.py"],  # needs those lines
    ["tools/build_rime_dict.py"],
]


def describe(data):
    """{"sha256", "lines"} of the bytes of a corpus export."""
    return {"sha256": hashlib.sha256(data).hexdigest(), "lines": data.count(b"\n")}


def check():
    """Raises CorpusUnavailable, saying how to refresh, unless CORPUS is the export tools/corpus.lock names."""
    where = CORPUS.relative_to(ROOT) if CORPUS.is_relative_to(ROOT) else CORPUS
    how = f"Copy that export from a checkout that has it, or refresh deliberately: {REFRESH} (downloads the latest Tatoeba export, " \
          f"rewrites {LOCK.name} and rebuilds the grammar, the dictionary fit, the pass lines and the sentence bank; commit what it changes)."
    try:
        locked = json.loads(LOCK.read_text())
    except (OSError, ValueError):
        raise CorpusUnavailable(f"{LOCK.name} is missing or unreadable. {how}") from None
    want = f"sha256 {locked['sha256'][:12]}…, {locked['lines']:,} lines"
    if not CORPUS.exists():
        raise CorpusUnavailable(f"{where} is missing; {LOCK.name} names the export it must be ({want}), and Tatoeba serves only its latest. {how}")
    have = describe(CORPUS.read_bytes())
    if have["sha256"] != locked["sha256"]:
        raise CorpusUnavailable(f"{where} is not the export the shipped files were built from. {LOCK.name}: {want}; the cache: "
                                f"sha256 {have['sha256'][:12]}…, {have['lines']:,} lines. {how}")


def mismatch():
    """Why the cached corpus cannot be used (the check() message), or None when it can."""
    try:
        check()
    except CorpusUnavailable as reason:
        return str(reason)


def fetch():
    """Makes sure CORPUS is the locked export. Raises CorpusUnavailable with the reason when it is not."""
    check()


def download():
    """The latest Tatoeba export, unpacked (at most DOWNLOAD_SECONDS for the transfer). Raises CorpusUnavailable."""
    url = URL
    try:
        curl = subprocess.run(["curl", "-fsSL", "--max-time", str(DOWNLOAD_SECONDS), url], stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE, timeout=DOWNLOAD_SECONDS + 10)
        if curl.returncode != 0:
            raise CorpusUnavailable(f"download from {url} failed: {curl.stderr.decode().strip() or curl.returncode}")
        unpacked = subprocess.run(["bunzip2"], input=curl.stdout, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=60)
    except subprocess.TimeoutExpired:
        raise CorpusUnavailable(f"download from {url} timed out") from None
    if unpacked.returncode != 0 or not unpacked.stdout:
        raise CorpusUnavailable(f"{url} did not give a bzip2 file: {unpacked.stderr.decode().strip()}")
    return unpacked.stdout


def run_rebuild(step, seconds):
    """Runs one of REBUILD; raises CorpusUnavailable when it fails or runs out of `seconds`."""
    try:
        done = subprocess.run([sys.executable, *step], cwd=ROOT, timeout=seconds)
    except subprocess.TimeoutExpired:
        raise CorpusUnavailable(f"{' '.join(step)} ran out of time") from None
    if done.returncode != 0:
        raise CorpusUnavailable(f"{' '.join(step)} failed ({done.returncode})")


def refresh(get=download, rebuild=run_rebuild, install=lambda: install_converter()):
    """The one deliberate change of the corpus: installs the converter, downloads the latest export, makes it CORPUS and
    rewrites the lock (the rebuilds read the corpus through fetch(), so both must be in place for them), then runs every build
    that reads it. When anything fails, the cache and the lock are put back exactly as they were (or removed if they did not
    exist); files a rebuild already wrote are for git to undo."""
    install()
    data = get()
    before = [(path, path.read_bytes() if path.exists() else None) for path in (CORPUS, LOCK)]
    try:
        CORPUS.parent.mkdir(parents=True, exist_ok=True)
        CORPUS.write_bytes(data)
        LOCK.write_text(json.dumps({**describe(data), "downloaded": datetime.date.today().isoformat(), "url": URL}, indent=2) + "\n")
        started = time.time()
        for step in REBUILD:
            rebuild(step, max(REBUILD_SECONDS - (time.time() - started), 1))
    except BaseException:
        for path, content in before:
            if content is None:
                path.unlink(missing_ok=True)
            else:
                path.write_bytes(content)
        raise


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
        if sys.argv[1:] == ["--refresh"]:
            refresh()
            print(f"corpus refreshed: {LOCK.name} rewritten and every build that reads it rerun; commit what changed")
        elif sys.argv[1:]:
            sys.exit(f"usage: python3 tools/{Path(__file__).name} [--refresh]")
        install_converter()
        fetch()
    except CorpusUnavailable as reason:
        print(f"corpus unavailable: {reason}", file=sys.stderr)
        sys.exit(1)
    print(f"corpus ready: {CORPUS}; converter ready: {OPENCC}")
