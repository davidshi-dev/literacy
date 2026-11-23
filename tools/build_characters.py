"""Adds the `characters` and `parts` tables (specs/022-character-breakdown, research R1) to the bundled dictionary.

    python3 tools/build_dict.py --characters     # only (re)write them in the built database
    (the full build runs it last)

Source: cjk-decomp (Apache-2.0), pinned by commit and sha256 in tools/cjkdecomp.lock and checked on every read; and
Unicode's EquivalentUnifiedIdeograph.txt (Unicode licence), pinned the same way in tools/ucd-equivalent.lock, which
links a radical form (⺮) to the character it stands for (竹): the form is shown, the character gives role and index.
When that character has no meaning, UnicodeData.txt (tools/ucd-names.lock) names the Kangxi radical (or, for a simplified form like 页, the C-SIMPLIFIED radical) to use instead.
Existing tables are never touched; word_order must already exist (the parts ranking reads its first 5,000 words).
"""
import hashlib
import json
import re
import sqlite3
import sys
import urllib.request
from collections import Counter, defaultdict
from pathlib import Path

import build_dict

ROOT = Path(__file__).resolve().parent.parent
LOCK = ROOT / "tools" / "cjkdecomp.lock"
CACHE = ROOT / "tools" / ".cache" / "cjk-decomp.txt"
EQUIVALENT_LOCK = ROOT / "tools" / "ucd-equivalent.lock"
EQUIVALENT_CACHE = ROOT / "tools" / ".cache" / "EquivalentUnifiedIdeograph.txt"
NAMES_LOCK = ROOT / "tools" / "ucd-names.lock"
NAMES_CACHE = ROOT / "tools" / ".cache" / "UnicodeData.txt"
RADICAL_FORM = "CJK RADICAL "
KANGXI = "KANGXI RADICAL "
SIMPLIFIED = ("CJK RADICAL C-SIMPLIFIED ", "CJK RADICAL SIMPLIFIED ")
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


def locked(lock):
    return json.loads(lock.read_text())


def checked(data: bytes, lock) -> bytes:
    got, pinned = hashlib.sha256(data).hexdigest(), locked(lock)["sha256"]
    if got != pinned:
        raise DecompUnavailable(f"the input is sha256 {got}, {lock.name} pins {pinned}")
    return data


def download() -> None:
    """Fetches the pinned inputs into the cache."""
    for lock, cache in ((LOCK, CACHE), (EQUIVALENT_LOCK, EQUIVALENT_CACHE), (NAMES_LOCK, NAMES_CACHE)):
        cache.parent.mkdir(parents=True, exist_ok=True)
        with urllib.request.urlopen(locked(lock)["url"], timeout=DOWNLOAD_SECONDS) as r:
            cache.write_bytes(checked(r.read(), lock))


def load(path: Path = CACHE, lock=None):
    if not path.exists():
        raise DecompUnavailable(f"{path} is missing: python3 tools/build_dict.py --characters --download-decomp")
    return checked(path.read_bytes(), lock or LOCK).decode("utf-8").splitlines()


def parse_equivalents(lines):
    """{radical form: the character it stands for} from EquivalentUnifiedIdeograph.txt lines ("2E85 ; 4EBB # ...")."""
    table = {}
    for line in lines:
        fields = line.split("#")[0].split(";")
        if len(fields) == 2:
            first, _, last = fields[0].strip().partition("..")  # a line may cover a range of forms
            character = chr(int(fields[1].strip(), 16))
            for code in range(int(first, 16), int(last or first, 16) + 1):
                if not is_stroke(chr(code)):  # a stroke is never a stand-in; a part with one shows no breakdown
                    table[chr(code)] = character
    return table


def parse_names(lines):
    """{radical form or Kangxi radical: its Unicode name} from UnicodeData.txt lines ("2EAE;CJK RADICAL BAMBOO;So;...")."""
    names = {}
    for line in lines:
        code, _, rest = line.partition(";")
        name = rest.partition(";")[0]
        if name.startswith((RADICAL_FORM, KANGXI)):  # RADICAL_FORM also covers SIMPLIFIED
            names[chr(int(code, 16))] = name
    return names


def stand_ins(equivalents, names):
    """{radical form: the character of the Kangxi radical with the same name}: "CJK RADICAL BAMBOO" -> "KANGXI RADICAL
    BAMBOO" -> 竹. For a form whose own equivalent has no meaning."""
    kangxi = {n[len(KANGXI):]: c for c, n in names.items() if n.startswith(KANGXI) and c in equivalents}
    return {c: equivalents[kangxi[n[len(RADICAL_FORM):]]] for c, n in names.items()
            if n.startswith(RADICAL_FORM) and n[len(RADICAL_FORM):] in kangxi}


KANGXI_AND_SIMPLIFIED = (KANGXI, *SIMPLIFIED)


def radical_names(equivalents, names):
    """{character: the Unicode name of the radical it is, lowercase}: 厂 -> "cliff", 足 -> "foot" (Kangxi), 页 -> "leaf"
    (CJK RADICAL C-SIMPLIFIED LEAF)."""
    return {equivalents[c]: re.sub("^(?:%s)" % "|".join(KANGXI_AND_SIMPLIFIED), "", n).lower() for c, n in names.items()
            if n.startswith(KANGXI_AND_SIMPLIFIED) and c in equivalents}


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


def is_toned(syllable):
    """A pinyin syllable with a tone mark (tones 1 to 4); the neutral tone has none."""
    return any(c in marks[:4] for marks in build_dict.TONE_MARKS.values() for c in syllable)


class Dictionary:
    """Single-character CC-CEDICT entries: readings and glosses. A character's readings are ordered usual first: the one
    most dictionary words containing it use at its position, neutral tone not counted (a tie keeps the entry order), so 足 is zú, not jù.
    A character that is a Kangxi radical (`radicals`) means that radical's Unicode name."""

    def __init__(self, db, radicals={}):
        self.radicals = radicals
        used = defaultdict(Counter)  # character -> reading -> words using it
        for simplified, pinyin in db.execute("SELECT simplified, pinyin FROM entries WHERE length(simplified) > 1"):
            syllables = pinyin.split()
            if len(syllables) == len(simplified) and not pinyin[:1].isupper():
                for c, syllable in zip(simplified, syllables):
                    if is_toned(syllable):  # a neutral tone is a grammatical use (儿 r, 子 zi), never the usual reading
                        used[c][syllable] += 1
        entries = defaultdict(list)
        for simplified, pinyin, definitions in db.execute(
                "SELECT simplified, pinyin, definitions FROM entries WHERE length(simplified) = 1 ORDER BY id"):
            if not pinyin[:1].isupper():  # not a proper name
                entries[simplified].append((pinyin, json.loads(definitions)))
        self.readings, self.senses = {}, {}
        for c, found in entries.items():
            found.sort(key=lambda e: -used[c][e[0]])  # stable: a tie keeps the entry order
            self.senses[c] = [s for _, senses in found for s in senses]
            self.readings[c] = [r for r, _ in found if " " not in r]
        self.readings = defaultdict(list, self.readings)
        self.senses = defaultdict(list, self.senses)

    def matching_reading(self, part, character):
        """The part's (usual first) reading with the character's final, or None."""
        finals = {final(r) for r in self.readings[character]}
        return next((r for r in self.readings[part] if final(r) in finals), None)

    def gloss(self, character, depth=0):
        """The first sense that means something, short: its first meaning (up to ";") without parenthesised notes.
        "variant of X" and "Kangxi radical N (X)" give X's, a quoted radical ('"water" radical ...') its word."""
        if character in self.radicals:
            return self.radicals[character]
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
    """The one rule for hiding a breakdown: no parts, a part that is not a character, or a bare stroke among them
    (owner, 2026-11-22). A radical form is a character: breakdown() maps it to the one Unicode links it to."""
    return not parts or any(is_node(p) or is_stroke(p) for p in parts)


def breakdown(character, table, dictionary, equivalents, stand_in={}):
    """(layout, parts) or None for a character with no breakdown: not in the file, or `shows_no_breakdown`. A radical
    form stands for its equivalent character, whose reading and meaning give its role; with no meaning there, for the
    Kangxi radical of the same name (`stand_ins`). Each part is {"part", "role", and its "reading" (sound) or "gloss" (meaning)}."""
    if character not in table:
        return None
    code, parts = table[character]
    if shows_no_breakdown(parts):
        return None
    out = []
    for shown in parts:
        part = equivalents.get(shown, shown)
        reading = dictionary.matching_reading(part, character) if part != character else None
        if not (reading or dictionary.gloss(part)) and shown in stand_in:
            part = stand_in[shown]
            reading = dictionary.matching_reading(part, character) if part != character else None
        stands_for = {"equivalent": part} if part != shown else {}  # the shown form, and who it stands for
        gloss = None if reading else dictionary.gloss(part)
        if reading:
            out.append({"part": shown, **stands_for, "role": "sound", "reading": reading})
        elif gloss:
            out.append({"part": shown, **stands_for, "role": "meaning", "gloss": gloss})
        else:
            out.append({"part": shown, **stands_for, "role": "shape"})
    return layout_name(code), out


def write(dictionary_path: Path, lines, equivalents, stand_in={}, radicals={}):
    """(Re)writes `characters` and `parts` for every character in a dictionary word."""
    table = parse(lines)
    db = sqlite3.connect(dictionary_path)
    dictionary = Dictionary(db, radicals)
    words = [w for (w,) in db.execute(f"SELECT word FROM word_order ORDER BY rank LIMIT {RANKED_WORDS}")]
    if not words:
        sys.exit("word_order is empty: run build_dict.py --word-order first")
    used = {c for (w,) in db.execute("SELECT DISTINCT simplified FROM entries") for c in w if is_han(c)}
    rows = {}
    for c in sorted(used):
        found = breakdown(c, table, dictionary, equivalents, stand_in)
        if found:
            rows[c] = found
    # Parts: the words (of the first 5,000) containing a character with the part, most words first.
    containing, order = defaultdict(set), []
    for i, word in enumerate(words):
        for c in dict.fromkeys(word):
            for p in rows.get(c, (None, []))[1]:
                identity = p.get("equivalent", p["part"])  # a radical form and its character are one part
                containing[identity].add(i)
                order.append((identity, i, c))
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
