#!/usr/bin/env python3
"""Builds the pinyin typing data for the keyboard.

Reads the bundled dictionary (CC-CEDICT readings, jieba frequencies), writes a Rime schema and
dictionary into tools/.cache/rime-src, compiles them with the `rime-compile` tool and copies the
compiled tables into Packages/LiteracyKit/Sources/RimeEngine/Resources/rime, so the phone never
compiles anything.

    python3 tools/build_rime_dict.py            # generate, compile, install
    python3 tools/build_rime_dict.py --no-compile
"""
import argparse
import itertools
import re
import shutil
import sqlite3
import subprocess
import unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PACKAGE = ROOT / "Packages" / "LiteracyKit"
DICTIONARY = PACKAGE / "Sources" / "LiteracyDictionary" / "Resources" / "cedict.sqlite"
SOURCE = ROOT / "tools" / ".cache" / "rime-src"
STAGING = ROOT / "tools" / ".cache" / "rime-user"
# librime reads prebuilt data from <shared data dir>/build.
INSTALL = PACKAGE / "Sources" / "RimeEngine" / "Resources" / "rime" / "build"
SCHEMA_ID = "literacy_pinyin"

HAN = re.compile(r"^[一-鿿]+$")
# Rime weights are integers with 1 as the floor. Every weight is multiplied by this so a share of the
# rarest word's weight stays below it and does not round up to a tie with a word's own reading.
WEIGHT_SCALE = 1000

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


def entries():
    """(text, code, weight) rows: Han-only words whose syllables line up with their characters.

    A word is also typable with any reading its characters have on their own (到了 is dao liao in
    CC-CEDICT, but 了 alone is also le). Each such reading weighs the word's own weight times the share
    of that reading among the character's readings, counted over the weighted words that contain the
    character (add-one smoothed). Shares are below 1 and every own reading weighs at least WEIGHT_SCALE, so a
    word's own reading always ranks first.
    """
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
    usage = {}
    for (text, own), weight in best.items():
        if len(text) > 1:
            for c, syllable in zip(text, own.split()):
                usage[(c, syllable)] = usage.get((c, syllable), 0) + max(weight, 1)

    def share(c, syllable):
        readings = singles[c]
        return (usage.get((c, syllable), 0) + 1) / (sum(usage.get((c, r), 0) for r in readings) + len(readings))

    rows = {key: max(weight, 1) * WEIGHT_SCALE for key, weight in best.items()}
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
                    factor *= share(c, s)
            key = (text, " ".join(syllables))
            rows[key] = max(rows.get(key, 0), max(int(max(weight, 1) * WEIGHT_SCALE * factor), 1))
    return [(text, syl, w) for (text, syl), w in sorted(rows.items())]


def write_source(rows):
    SOURCE.mkdir(parents=True, exist_ok=True)
    (SOURCE / "default.yaml").write_text(DEFAULT_YAML)
    (SOURCE / f"{SCHEMA_ID}.schema.yaml").write_text(SCHEMA_YAML)
    with open(SOURCE / f"{SCHEMA_ID}.dict.yaml", "w") as f:
        f.write(f"---\nname: {SCHEMA_ID}\nversion: \"1\"\nsort: by_weight\nuse_preset_vocabulary: false\n...\n")
        for text, syllables, weight in rows:
            f.write(f"{text}\t{syllables}\t{weight}\n")


def compile_and_install():
    if STAGING.exists():
        shutil.rmtree(STAGING)
    STAGING.mkdir(parents=True)
    # The package declares this folder as a resource, so it must exist for the tool to build.
    INSTALL.mkdir(parents=True, exist_ok=True)
    subprocess.run(["swift", "run", "-c", "release", "--package-path", str(PACKAGE), "rime-compile",
                    str(SOURCE), str(STAGING)], check=True)
    shutil.rmtree(INSTALL)
    INSTALL.mkdir(parents=True)
    for built in (STAGING / "build").iterdir():
        shutil.copy(built, INSTALL / built.name)
    print("installed", sorted(p.name for p in INSTALL.iterdir()))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--no-compile", action="store_true")
    args = ap.parse_args()
    rows = entries()
    write_source(rows)
    print(f"{len(rows)} entries written to {SOURCE}")
    if not args.no_compile:
        compile_and_install()


if __name__ == "__main__":
    main()
