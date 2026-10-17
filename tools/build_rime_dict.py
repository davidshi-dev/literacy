#!/usr/bin/env python3
"""Builds the pinyin typing data for the keyboard.

Reads the bundled dictionary (CC-CEDICT readings, jieba frequencies) and the words jieba has that CC-CEDICT lacks, writes a Rime schema and
dictionary into tools/.cache/rime-src, compiles them with the `rime-compile` tool and copies the
compiled tables into Packages/LiteracyKit/Sources/RimeEngine/Resources/rime, so the phone never
compiles anything.

    python3 tools/build_rime_dict.py            # fit the weight scale, generate, compile, install
    python3 tools/build_rime_dict.py --no-compile

The scale that multiplies every dictionary weight (so that dictionary weights and the grammar model
balance) is fitted here on every build, from the training sentences only (research R26).
"""
import argparse
import itertools
import time
import re
import shutil
import sqlite3
import subprocess
import unicodedata
from pathlib import Path

import build_dict
import build_rime_grammar
import rime_corpus

ROOT = Path(__file__).resolve().parent.parent
PACKAGE = ROOT / "Packages" / "LiteracyKit"
DICTIONARY = PACKAGE / "Sources" / "LiteracyDictionary" / "Resources" / "cedict.sqlite"
SOURCE = ROOT / "tools" / ".cache" / "rime-src"
STAGING = ROOT / "tools" / ".cache" / "rime-user"
# librime reads prebuilt data from <shared data dir>/build.
INSTALL = PACKAGE / "Sources" / "RimeEngine" / "Resources" / "rime" / "build"
SCHEMA_ID = "literacy_pinyin"
FIT = ROOT / "tools" / ".cache" / "rime-fit"
# Candidate scales for the weight fit (research R26); the best one is taken, the smaller on a tie.
SCALES = [1, 3, 10, 30, 100, 300, 1000, 3000, 10000]
FIT_SENTENCES = 600  # at most this many fit-split sentences are scored per scale
FIT_LENGTH = range(4, 13)  # Han characters in a scored sentence
MAX_WORD = 6

HAN = re.compile(r"^[一-鿿]+$")

DEFAULT_YAML = f"""\
config_version: "1"
schema_list:
  - schema: {SCHEMA_ID}
menu:
  page_size: 9
"""

# Toneless full pinyin, v for ü, apostrophe splits syllables; fuzzy pairs and the grammar model are set below.
SCHEMA_YAML = f"""\
schema:
  schema_id: {SCHEMA_ID}
  name: Literacy Pinyin
  version: "1"

engine:
  processors:
    - speller
    - selector
    - navigator
    - express_editor
  segmentors:
    - abc_segmentor
    - punct_segmentor
    - fallback_segmentor
  translators:
    - punct_translator
    - script_translator
  filters:
    - uniquifier

speller:
  alphabet: "abcdefghijklmnopqrstuvwxyz"
  delimiter: " '"
  algebra:
    - derive/^([nl])ve$/$1ue/
    # Fuzzy pinyin, always on: these pairs can be mixed up, either way round.
    - derive/^([zcs])h/$1/
    - derive/^([zcs])([^h])/$1h$2/
    - derive/([aei])n$/$1ng/
    - derive/([aei])ng$/$1n/

# librime's own penalties (-12/-24/-12/-18). Swept on the sentence and phrase test lists (research R22):
# milder values lifted first-place phrases a little and lowered sentences, so the defaults stay.
grammar:
  language: zh-hans-literacy
  collocation_penalty: -12
  weak_collocation_penalty: -12
  non_collocation_penalty: -24
  rear_penalty: -18

translator:
  dictionary: {SCHEMA_ID}
  enable_completion: true
  enable_sentence: true
  enable_user_dict: true
  # The sentence maker only sees this many words per span (default 1, which left the grammar nothing
  # to choose between), and offers this many whole-sentence alternatives (default 1; more than 3 changed nothing).
  max_homophones: 12
  max_sentences: 3
  sentence_cutoff_threshold: 1.0
  preedit_format: []

punctuator:
  full_shape: &marks
    ",": "，"
    ".": "。"
    "?": "？"
    "!": "！"
    ";": "；"
    ":": "："
    "\\\\": "、"
    "(": "（"
    ")": "）"
  half_shape: *marks
"""


def code(pinyin: str):
    """Toneless syllables of a CC-CEDICT reading: ü is v, a lone r (erhua) is er; None if unusable."""
    out = []
    for syllable in pinyin.split():
        for u in "üǖǘǚǜÜǕǗǙǛ":
            syllable = syllable.replace(u, "v")
        syllable = syllable.replace("u:", "v").replace("U:", "V")
        folded = unicodedata.normalize("NFD", syllable)
        folded = "".join(c for c in folded if not unicodedata.combining(c)).lower()
        folded = re.sub(r"[1-5]$", "", folded)
        if folded == "r":
            folded = "er"
        if not re.fullmatch(r"[a-z]+", folded):
            return None
        out.append(folded)
    return out


def words():
    """Each Han-only word and code (its own reading) with its frequency, and the readings of each single character."""
    db = sqlite3.connect(DICTIONARY)
    best = {}
    singles = {}
    for text, pinyin, frequency in db.execute("SELECT simplified, pinyin, frequency FROM entries"):
        if not HAN.match(text):
            continue
        syllables = code(pinyin)
        if not syllables or len(syllables) != len(text):
            continue
        key = (text, " ".join(syllables))
        best[key] = max(best.get(key, 0), frequency)
        if len(text) == 1:
            singles.setdefault(text, set()).add(syllables[0])
    return best, singles


def share(c, syllable, usage, singles):
    """The share of one reading among the readings of a character, over the weighted words that contain it (add-one smoothed)."""
    readings = singles[c]
    return (usage.get((c, syllable), 0) + 1) / (sum(usage.get((c, r), 0) for r in readings) + len(readings))


def usage_counts(best):
    usage = {}
    for (text, own), weight in best.items():
        if len(text) > 1:
            for c, syllable in zip(text, own.split()):
                usage[(c, syllable)] = usage.get((c, syllable), 0) + max(weight, 1)
    return usage


def jieba_only(best, singles, usage, cut):
    """(word, code) -> jieba count for the words in jieba's dict.txt that CC-CEDICT lacks, with at least `cut` counts.
    CC-CEDICT does not know them, so each is read from its characters' own readings: at every position the reading
    with the largest share. The other readings are alternatives, as for CC-CEDICT words (see entries)."""
    if not build_dict.FREQ_CACHE.exists():
        build_dict.download_frequencies()
    known = {text for text, _ in best}
    found = {}
    for word, count in build_dict.load_frequencies(build_dict.FREQ_CACHE).items():
        if (count < cut or len(word) < 2 or not HAN.match(word) or word in known
                or any(c not in singles for c in word)):
            continue
        read = [max(sorted(singles[c]), key=lambda r: share(c, r, usage, singles)) for c in word]
        found[(word, " ".join(read))] = count
    return found


def lexicon(cut=None):
    """(words with a reading of their own and their weight, readings of each single character, usage).
    `cut` is the smallest jieba count of the words CC-CEDICT lacks that are added; None adds none."""
    best, singles = words()
    usage = usage_counts(best)
    if cut is not None:
        best = {**best, **jieba_only(best, singles, usage, cut)}
    return best, singles, usage


def entries(cut=None):
    """(text, code, weight) rows: Han-only words whose syllables line up with their characters.

    A word is also typable with any reading its characters have on their own (到了 is dao liao in
    CC-CEDICT, but 了 alone is also le). Each such reading weighs the word's own weight times the share
    of that reading among the character's readings, counted over the weighted words that contain the
    character (add-one smoothed). An alternative reading is a candidate only after every word that really has
    that code: it is mapped into (0, smallest real weight for the code) in the order of its share weight.

    Words from jieba that CC-CEDICT lacks (`cut`, see jieba_only) count as real words with their jieba count,
    which is also where CC-CEDICT words get their weight from, so the two compete on the same scale (research R28).
    """
    best, singles, usage = lexicon(cut)

    # A real word weighs at least 1 (as on main), so alternatives have room below it.
    real = {key: max(weight, 1) for key, weight in best.items()}
    smallest = {}
    for (text, code_), weight in real.items():
        smallest[code_] = min(smallest.get(code_, weight), weight)
    alternatives = {}
    for (text, own), weight in best.items():
        own_syllables = own.split()
        choices = [sorted(singles.get(c, set()) - {s}) for c, s in zip(text, own_syllables)]
        # Each position keeps its own reading (None) or takes another reading of the character alone.
        for combo in itertools.product(*[[None, *options] for options in choices]):
            if all(s is None for s in combo):
                continue
            factor = 1.0
            syllables = []
            for c, s, own_syllable in zip(text, combo, own_syllables):
                syllables.append(s or own_syllable)
                if s:
                    factor *= share(c, s, usage, singles)
            key = (text, " ".join(syllables))
            if key not in real:
                alternatives[key] = max(alternatives.get(key, 0), max(weight, 1) * factor)
    rows = dict(real)
    for (text, code_), x in alternatives.items():
        # x / (x + m) < 1 and grows with x, so the order among alternatives is kept below every real word.
        m = smallest.get(code_)
        rows[(text, code_)] = x if m is None else m * x / (x + m)
    return [(text, syl, w) for (text, syl), w in sorted(rows.items())]


def choose_cut(candidates, budget):
    """The smallest jieba count to keep, from (count, rows) per candidate word: words are taken from the most
    frequent down, a whole count at a time, while the rows they add stay within `budget`. None when not even the
    most frequent count fits."""
    groups = {}
    for count, rows in candidates:
        groups[count] = groups.get(count, 0) + rows
    cut, total = None, 0
    for count in sorted(groups, reverse=True):
        total += groups[count]
        if total > budget:
            break
        cut = count
    return cut


def jieba_cut():
    """The smallest jieba count (of the words CC-CEDICT lacks) that gets a row (research R28): the table may at most
    double, so the added rows (one per combination of the characters' readings) are at most the rows CC-CEDICT gives."""
    best, singles, usage = lexicon(None)
    budget = len(entries(None))
    candidates = jieba_only(best, singles, usage, 0)

    def rows(text):
        n = 1
        for c in text:
            n *= len(singles[c])
        return n

    cut = choose_cut([(count, rows(text)) for (text, _), count in candidates.items()], budget)
    kept = [text for (text, _), count in candidates.items() if cut is not None and count >= cut]
    print(f"jieba count cut {cut}: {len(kept)} of {len(candidates)} words, about {sum(map(rows, kept))} rows "
          f"on {budget} (at most {budget} added)")
    return cut


def reader():
    """text -> toneless code of its most frequent reading, for typing a sentence in pinyin."""
    best, _ = words()
    chosen = {}
    for (text, syllables), weight in best.items():
        if text not in chosen or weight > chosen[text][0]:
            chosen[text] = (weight, syllables)
    return {text: syllables for text, (_, syllables) in chosen.items()}


def fit_sentences(fit):
    """(letters, text) for the scored sentences: one Han run, read word by word (longest word first)."""
    reading = reader()
    rows = []
    for runs in fit:
        if len(runs) != 1 or len(runs[0]) not in FIT_LENGTH:
            continue
        text, syllables, i = runs[0], [], 0
        while i < len(text):
            for n in range(min(MAX_WORD, len(text) - i), 0, -1):
                if text[i:i + n] in reading:
                    syllables.append(reading[text[i:i + n]])
                    i += n
                    break
            else:
                break
        if i == len(text):
            rows.append(("".join(s.replace(" ", "") for s in syllables), text))
    return rows[:FIT_SENTENCES]


STEP_SECONDS = 600       # one `swift run` (a release build the first time) never runs longer
DEADLINE_SECONDS = 1500  # the whole build never runs longer (bounded runs, CLAUDE.md)
STARTED = time.time()


def swift_tool(*args):
    left = DEADLINE_SECONDS - (time.time() - STARTED)
    if left <= 0:
        raise SystemExit(f"build_rime_dict.py passed its {DEADLINE_SECONDS} s deadline; stopping")
    try:
        return subprocess.run(["swift", "run", "-c", "release", "--package-path", str(PACKAGE), "rime-compile", *args],
                              check=True, stdout=subprocess.PIPE, text=True, timeout=min(STEP_SECONDS, left)).stdout
    except subprocess.TimeoutExpired as late:
        raise SystemExit(f"rime-compile {' '.join(args[:1])} timed out after {late.timeout:.0f} s") from None


def fit_scale(rows):
    """The scale in SCALES with the most first-place sentences on the fit split (top 1, whole sentence),
    scored against a grammar model counted without that split."""
    started = time.time()
    rest, fit = rime_corpus.fit_split(rime_corpus.sentence_runs())
    sentences = fit_sentences(fit)
    FIT.mkdir(parents=True, exist_ok=True)
    scored = FIT / "sentences.tsv"
    scored.write_text("".join(f"{letters}\t{text}\n" for letters, text in sentences))
    build_rime_grammar.build(build_rime_grammar.count(1, rest), FIT / "shared" / f"{build_rime_grammar.LANGUAGE}.gram")
    results = {}
    for scale in SCALES:
        compile_to_staging(rows, scale)
        shared = FIT / "shared"
        shutil.rmtree(shared / "build", ignore_errors=True)
        shutil.copytree(STAGING / "build", shared / "build")
        hits, total = map(int, swift_tool("score", str(shared), str(FIT / "user"), str(scored)).split())
        results[scale] = hits
        print(f"  scale {scale}: {hits}/{total} first")
    best = max(SCALES, key=lambda scale: (results[scale], -scale))
    print(f"fitted weight scale {best} ({results[best]}/{total} first on {total} fit sentences, "
          f"range {SCALES[0]}..{SCALES[-1]}, {time.time() - started:.0f} s)")
    if best in (SCALES[0], SCALES[-1]):
        print("warning: the best scale is at the edge of the range; widen SCALES")
    return best


def write_source(rows, scale):
    SOURCE.mkdir(parents=True, exist_ok=True)
    (SOURCE / "default.yaml").write_text(DEFAULT_YAML)
    (SOURCE / f"{SCHEMA_ID}.schema.yaml").write_text(SCHEMA_YAML)
    with open(SOURCE / f"{SCHEMA_ID}.dict.yaml", "w") as f:
        f.write(f"---\nname: {SCHEMA_ID}\nversion: \"1\"\nsort: by_weight\nuse_preset_vocabulary: false\n...\n")
        for text, syllables, weight in rows:
            f.write(f"{text}\t{syllables}\t{weight * scale!r}\n")


def compile_to_staging(rows, scale):
    write_source(rows, scale)
    if STAGING.exists():
        shutil.rmtree(STAGING)
    STAGING.mkdir(parents=True)
    # The package declares this folder as a resource, so it must exist for the tool to build.
    INSTALL.mkdir(parents=True, exist_ok=True)
    swift_tool(str(SOURCE), str(STAGING))


def install():
    shutil.rmtree(INSTALL)
    INSTALL.mkdir(parents=True)
    for built in (STAGING / "build").iterdir():
        shutil.copy(built, INSTALL / built.name)
    print("installed", sorted(p.name for p in INSTALL.iterdir()))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--no-compile", action="store_true")
    args = ap.parse_args()
    if args.no_compile:
        rows = entries(jieba_cut())
        write_source(rows, 1)
        print(f"{len(rows)} entries written to {SOURCE} (scale 1, not fitted)")
        return
    rows = entries(jieba_cut())
    scale = fit_scale(rows)
    compile_to_staging(rows, scale)
    print(f"{len(rows)} entries, weight scale {scale}, written to {SOURCE}")
    install()


if __name__ == "__main__":
    main()
