"""Adds the `characters` and `parts` tables (specs/022-character-breakdown, research R1) to the bundled dictionary.

    python3 tools/build_dict.py --characters     # only (re)write them in the built database
    (the full build runs it last)

Source: cjk-decomp (Apache-2.0), pinned by commit and sha256 in tools/cjkdecomp.lock and checked on every read.
Existing tables are never touched; word_order must already exist (the parts ranking reads its first 5,000 words).
"""
import hashlib
import json
import re
import sqlite3
import sys
import urllib.request
from collections import defaultdict
from pathlib import Path

import build_dict

ROOT = Path(__file__).resolve().parent.parent
LOCK = ROOT / "tools" / "cjkdecomp.lock"
CACHE = ROOT / "tools" / ".cache" / "cjk-decomp.txt"
RANKED_WORDS = 5000
EXAMPLES = 5
DOWNLOAD_SECONDS = 60

LINE = re.compile(r"^(.+?):([a-z0-9/]+)\((.*)\)$")
INITIALS = ("zh", "ch", "sh", *"bpmfdtnlgkhjqxrzcs")
VARIANT = re.compile(r"(?:[A-Za-z]+ )?variant of (?:[^\s|\[,;]\|)?([^\s|\[,;])(?:\[|$|\s|,|;)")
RADICAL = re.compile(r"Kangxi radical \d+ \(([^\s|\[)])(?:\[[^\]]*\])?\)")
QUOTED_RADICAL = re.compile(r'"([^"]+)"(?: or "[^"]+")* radical')
NOTE = re.compile(r"\s*\([^()]*\)")


class DecompUnavailable(Exception):
    pass


def locked():
    return json.loads(LOCK.read_text())


def checked(data: bytes) -> bytes:
    got = hashlib.sha256(data).hexdigest()
    if got != locked()["sha256"]:
        raise DecompUnavailable(f"cjk-decomp.txt is sha256 {got}, tools/cjkdecomp.lock pins {locked()['sha256']}")
    return data


def download() -> Path:
    CACHE.parent.mkdir(parents=True, exist_ok=True)
    with urllib.request.urlopen(locked()["url"], timeout=DOWNLOAD_SECONDS) as r:
        CACHE.write_bytes(checked(r.read()))
    return CACHE


def load(path: Path = CACHE):
    if not path.exists():
        raise DecompUnavailable(f"{path} is missing: python3 tools/build_dict.py --characters --download-decomp")
    return checked(path.read_bytes()).decode("utf-8").splitlines()


def parse(lines):
    """{node: (layout code, [parts])}."""
    table = {}
    for line in lines:
        m = LINE.match(line.strip())
        if m:
            table[m.group(1)] = (m.group(2), [p for p in m.group(3).split(",") if p])
    return table


def is_han(c):
    return "一" <= c <= "鿿" or "㐀" <= c <= "䶿" or "\U00020000" <= c <= "\U0002ffff"


def is_stroke(p):
    return len(p) == 1 and "㇀" <= p <= "㇣"


def is_node(p):
    """A cjk-decomp five-digit node: a shape that is not a character."""
    return re.fullmatch(r"\d{5}", p) is not None


def layout_name(code):
    """cjk-decomp's top-level layout: a across, d down, s and w surrounding or within; the rest (repeats, locks) are other."""
    return {"a": "left-right", "d": "top-bottom", "s": "enclosing", "w": "enclosing"}.get(code[0], "other")


def final(syllable):
    """'qīng' -> 'ing', 'jū' -> 'ü', 'yuè' -> 'üe', 'wǒ' -> 'uo': the pinyin final, tone and spelling rules undone."""
    toneless = {m: base for base, marks in build_dict.TONE_MARKS.items() for m in marks}  # not at import: a cycle
    s = "".join(toneless.get(c, c) for c in syllable.lower())
    if s[:2] in INITIALS:
        rest = s[2:]
    elif s[0] in "bpmfdtnlgkhjqxrzcs":
        rest = s[1:]
        if s[0] in "jqx" and rest.startswith("u"):
            rest = "ü" + rest[1:]
    elif s[0] == "y":
        rest = s[1:]
        if rest.startswith("u"):
            rest = "ü" + rest[1:]
        elif not rest.startswith("i"):
            rest = "i" + rest
        rest = "iu" if rest == "iou" else rest
    elif s[0] == "w":
        rest = s[1:] if s[1:2] == "u" else "u" + s[1:]
        rest = {"uei": "ui", "uen": "un"}.get(rest, rest)
    else:
        rest = s
    return rest


def short_gloss(sense):
    """'(bound form) to eat; to consume' -> 'to eat'; 'handle (CL:把[ba3])' -> 'handle'."""
    return " ".join(NOTE.sub("", sense).split(";")[0].split())


class Dictionary:
    """Single-character CC-CEDICT entries: readings (any reading counts) and glosses."""

    def __init__(self, db):
        self.readings = defaultdict(list)
        self.senses = defaultdict(list)
        for simplified, pinyin, definitions in db.execute(
                "SELECT simplified, pinyin, definitions FROM entries WHERE length(simplified) = 1 ORDER BY id"):
            if pinyin[:1].isupper():  # a proper name
                continue
            self.senses[simplified] += json.loads(definitions)
            if " " not in pinyin:
                self.readings[simplified].append(pinyin)

    def matching_reading(self, part, character):
        """The part's reading with the character's final, or None."""
        finals = {final(r) for r in self.readings[character]}
        return next((r for r in self.readings[part] if final(r) in finals), None)

    def gloss(self, character, depth=0):
        """The first sense that means something, short: its first meaning (up to ";") without parenthesised notes.
        "variant of X" and "Kangxi radical N (X)" give X's, a quoted radical ('"water" radical ...') its word."""
        if depth > 3:
            return None
        for sense in self.senses[character]:
            followed = VARIANT.match(sense) or RADICAL.search(sense)
            if followed:
                found = self.gloss(followed.group(1), depth + 1)
                if found:
                    return found
                continue
            quoted = QUOTED_RADICAL.match(sense)
            if quoted:
                return quoted.group(1)
            if not sense.strip().lower().startswith(build_dict.CROSS_REFERENCE):
                short = short_gloss(sense)
                if short:
                    return short
        return None


def shows_no_breakdown(parts):
    """The one rule for hiding a breakdown: no parts, a part that is not a character, or strokes only.
    (Open owner question: also hide one with a bare stroke or radical form among its parts.)"""
    return not parts or any(is_node(p) for p in parts) or all(is_stroke(p) for p in parts)


def breakdown(character, table, dictionary):
    """(layout, parts) or None for a character with no breakdown: not in the file, made only of strokes, or with a
    part that is not a character. Each part is {"part", "role", and its "reading" (sound) or "gloss" (meaning)}."""
    if character not in table:
        return None
    code, parts = table[character]
    if shows_no_breakdown(parts):
        return None
    out = []
    for part in parts:
        reading = dictionary.matching_reading(part, character) if part != character else None
        gloss = None if reading else dictionary.gloss(part)
        if reading:
            out.append({"part": part, "role": "sound", "reading": reading})
        elif gloss:
            out.append({"part": part, "role": "meaning", "gloss": gloss})
        else:
            out.append({"part": part, "role": "shape"})
    return layout_name(code), out


def write(dictionary_path: Path, lines):
    """(Re)writes `characters` and `parts` for every character in a dictionary word."""
    table = parse(lines)
    db = sqlite3.connect(dictionary_path)
    dictionary = Dictionary(db)
    words = [w for (w,) in db.execute(f"SELECT word FROM word_order ORDER BY rank LIMIT {RANKED_WORDS}")]
    if not words:
        sys.exit("word_order is empty: run build_dict.py --word-order first")
    used = {c for (w,) in db.execute("SELECT DISTINCT simplified FROM entries") for c in w if is_han(c)}
    rows = {}
    for c in sorted(used):
        found = breakdown(c, table, dictionary)
        if found:
            rows[c] = found
    # Parts: the words (of the first 5,000) containing a character with the part, most words first.
    containing, order = defaultdict(set), []
    for i, word in enumerate(words):
        for c in dict.fromkeys(word):
            for p in rows.get(c, (None, []))[1]:
                if is_stroke(p["part"]):  # a stroke is not a part to learn
                    continue
                containing[p["part"]].add(i)
                order.append((p["part"], i, c))
    examples = defaultdict(list)
    for part, _, c in sorted(order, key=lambda t: t[1]):
        if c not in examples[part] and len(examples[part]) < EXAMPLES:
            examples[part].append(c)
    ranked = sorted(containing, key=lambda p: (-len(containing[p]), p))
    db.execute("DROP TABLE IF EXISTS characters")
    db.execute("DROP TABLE IF EXISTS parts")
    db.execute("CREATE TABLE characters(character TEXT PRIMARY KEY, layout TEXT NOT NULL, parts TEXT NOT NULL) WITHOUT ROWID")
    db.execute("CREATE TABLE parts(part TEXT PRIMARY KEY, meaning TEXT, rank INTEGER NOT NULL, examples TEXT NOT NULL) WITHOUT ROWID")
    db.executemany("INSERT INTO characters VALUES (?, ?, ?)",
                   [(c, layout, json.dumps(parts, ensure_ascii=False)) for c, (layout, parts) in rows.items()])
    db.executemany("INSERT INTO parts VALUES (?, ?, ?, ?)",
                   [(p, dictionary.gloss(p), n, "".join(examples[p])) for n, p in enumerate(ranked, 1)])
    db.commit()
    db.execute("VACUUM")
    db.close()
    print(f"characters: {len(rows)} of {len(used)} dictionary characters, parts: {len(ranked)}, "
          f"{dictionary_path.stat().st_size / 1024 / 1024:.2f} MiB file")
