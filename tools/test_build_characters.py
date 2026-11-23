"""Tests for tools/build_characters.py on fixture lines (no network): python3 -m unittest discover -s tools -p 'test_*.py'"""
import contextlib
import hashlib
import io
import json
import sqlite3
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import build_characters as bc

DECOMP = [
    "清:a(氵,青)",
    "河:a(氵,可)",
    "氵:d(⺀,㇀)",
    "青:d(龶,月)",
    "好:a(女,子)",
    "女:ra(㇒)",
    "子:d(了,一)",
    "一:me(㇐)",
    "二:rd(㇐)",
    "了:d(㇆,㇚)",
    "忙:a(忄,亡)",
    "忄:w(㇑,八)",
    "心:d(㇃,必)",
    "忆:a(忄,乙)",
    "字:d(宀,子)",
    "宀:d(㇑,㇖)",
    "怎:d(10001,心)",
    "10001:a(丿,亠)",
    "回:s(囗,口)",
    "鸟:me(㇖)",
    "他:a(亻,也)",
    "亻:d/t(㇒,㇑)",
    "也:d(乜,丨)",
    "乙:a(㇑,㇐)",
    "亡:d(亠,乚)",
    "八:d(㇒,㇏)",
    "龶:d(㇐,屮)",
    "月:d(㇑,二)",
    "可:d(口,丁)",
    "口:d(㇑,㇕)",
    "丁:d/t(一,㇚)",
    "笔:d(⺮,毛)",
    "跟:a(⻊,艮)",
    "劲:a(⺈,力)",
    "厅:d(厂,丁)",
    "顶:a(丁,页)",
    "造:a(句,告)",
]
EQUIVALENTS = {"⺮": "竹", "⻊": "\U00027fb7", "⺈": "刀"}  # 𧾷 and 刀 have no entry
STAND_INS = {"⻊": "足", "⺮": "足"}  # the second must not win: 竹 has a meaning
NAMES = bc.parse_names(["5382;CJK UNIFIED IDEOGRAPH-5382;Lo;0;L;;;;;N;;;;;",
                        "2F1D;KANGXI RADICAL CLIFF;So;0;ON;<compat> 5382;;;;N;;;;;",
                        "2FB3;KANGXI RADICAL LEAF;So;0;ON;<compat> 9801;;;;N;;;;;",
                        "2EDA;CJK RADICAL C-SIMPLIFIED LEAF;So;0;ON;;;;;N;;;;;",
                        "2F9B;KANGXI RADICAL FOOT;So;0;ON;<compat> 8DB3;;;;N;;;;;"])
KANGXI = {"\u2f1d": "厂", "\u2fb3": "頁", "\u2eda": "页", "\u2f9b": "足"}  # EquivalentUnifiedIdeograph.txt: Kangxi radical -> character
# id order is what the build reads: a character's first listed sense wins.
ENTRIES = [
    ("清", "qīng", ["clear"]),
    ("河", "hé", ["river"]),
    ("氵", "shuǐ", ['"water" radical in Chinese characters (Kangxi radical 85), occurring in 沒|没[mei2]', "see also 三點水|三点水[san1 dian3 shui3]"]),
    ("青", "Qīng", ["short name for Qinghai 青海[Qing1 hai3]"]),
    ("青", "qīng", ["green", "blue"]),
    ("可", "kě", ["can"]),
    ("好", "hǎo", ["good"]),
    ("好", "hào", ["to like"]),
    ("女", "nǚ", ["female"]),
    ("子", "zǐ", ["son; child; seed (CL:個|个[ge4])"]),
    ("字", "zì", ["character"]),
    ("忙", "máng", ["busy"]),
    ("忄", "xīn", ["Kangxi radical 61 (心[xin1]) as a vertical side element"]),
    ("心", "xīn", ["heart"]),
    ("忆", "yì", ["to recall"]),
    ("乙", "yǐ", ["second heavenly stem"]),
    ("亡", "wáng", ["to die"]),
    ("八", "bā", ["eight"]),
    ("亻", "rén", ["variant of 人[ren2]"]),
    ("人", "rén", ["person"]),
    ("他", "tā", ["he"]),
    ("也", "yě", ["also"]),
    ("回", "huí", ["to return"]),
    ("口", "kǒu", ["(bound form) mouth (CL:張|张[zhang1]) (side part of split; shape); opening"]),
    ("宀", "mián", ["see 宀字頭|宀字头[mian2 zi4 tou2]", "roof"]),
    ("怎", "zěn", ["how"]),
    ("一", "yī", ["one"]),
    ("二", "èr", ["two"]),
    ("鸟", "niǎo", ["bird"]),
    ("月", "yuè", ["moon"]),
    ("竹", "zhú", ["bamboo"]),
    ("毛", "máo", ["hair"]),
    ("笔", "bǐ", ["pen"]),
    ("足", "jù", ["excessive"]),
    ("足", "zú", ["foot"]),
    ("满足", "mǎn zú", ["to be satisfied"]),
    ("足球", "zú qiú", ["soccer"]),
    ("儿", "ér", ["child"]),
    ("儿", "r", ["non-syllabic diminutive suffix"]),
    ("花儿", "huā r", ["flower"]),
    ("鸟儿", "niǎo r", ["bird"]),
    ("儿子", "ér zi", ["son"]),
    ("爱好", "ài hào", ["hobby"]),
    ("跟", "gēn", ["heel"]),
    ("劲", "jìn", ["strength"]),
    ("你好", "nǐ hǎo", ["hello"]),
    ("厅", "tīng", ["hall"]),
    ("厂", "chǎng", ["factory"]),
    ("顶", "dǐng", ["top"]),
    ("页", "yè", ["page"]),
    ("造", "zào", ["to make"]),
    ("句", "gōu", ["to hook"]),
    ("句", "jù", ["sentence"]),
    ("句子", "jù zi", ["sentence"]),
    ("造句", "zào jù", ["to make a sentence"]),
]
WORDS = ["好", "清", "河", "字", "他", "你好", "回", "笔", "跟", "劲", "厅", "顶", "造"]


def dictionary():
    path = Path(tempfile.mkdtemp()) / "d.sqlite"
    db = sqlite3.connect(path)
    db.execute("CREATE TABLE entries(id INTEGER PRIMARY KEY, simplified TEXT, pinyin TEXT, definitions TEXT)")
    db.executemany("INSERT INTO entries(simplified, pinyin, definitions) VALUES (?, ?, ?)",
                   [(s, p, json.dumps(d, ensure_ascii=False)) for s, p, d in ENTRIES])
    db.execute("CREATE TABLE word_order(rank INTEGER PRIMARY KEY, word TEXT NOT NULL)")
    db.executemany("INSERT INTO word_order(word) VALUES (?)", [(w,) for w in WORDS])
    db.commit()
    db.close()
    return path


def written():
    path = dictionary()
    with contextlib.redirect_stdout(io.StringIO()):
        bc.write(path, DECOMP, EQUIVALENTS, STAND_INS, bc.radical_names(KANGXI, NAMES))
    return sqlite3.connect(path)


def row(db, character):
    found = db.execute("SELECT layout, parts FROM characters WHERE character = ?", (character,)).fetchone()
    return None if found is None else (found[0], {p["part"]: p for p in json.loads(found[1])}, json.loads(found[1]))


class RowTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.db = written()

    def test_layout_and_ordered_parts(self):
        layout, _, parts = row(self.db, "好")
        self.assertEqual(layout, "left-right")
        self.assertEqual([p["part"] for p in parts], ["女", "子"])
        self.assertEqual(row(self.db, "字")[0], "top-bottom")
        self.assertEqual(row(self.db, "回")[0], "enclosing")

    def test_no_row_for_strokes_only(self):
        for c in "一二鸟":
            self.assertIsNone(row(self.db, c), c)

    def test_no_row_for_a_character_with_a_bare_stroke_among_its_parts(self):
        for c in "忄宀":  # 忄 (㇑,八) and 宀 (㇑,㇖)
            self.assertIsNone(row(self.db, c), c)

    def test_a_radical_form_stands_for_the_character_unicode_links_it_to(self):
        layout, by, parts = row(self.db, "笔")
        self.assertEqual([p["part"] for p in parts], ["⺮", "毛"])  # the shape you see in 笔
        self.assertEqual(by["⺮"], {"part": "⺮", "equivalent": "竹", "role": "meaning", "gloss": "bamboo"})
        self.assertNotIn("equivalent", by["毛"])
        self.assertIsNone(self.db.execute("SELECT 1 FROM parts WHERE part = '⺮'").fetchone())  # one part with 竹
        self.assertEqual(self.db.execute("SELECT meaning, examples FROM parts WHERE part = '竹'").fetchone(), ("bamboo", "笔"))

    def test_a_radical_form_whose_equivalent_has_no_meaning_takes_the_same_named_kangxi_radical(self):
        _, by, _ = row(self.db, "跟")
        self.assertEqual(by["⻊"], {"part": "⻊", "equivalent": "足", "role": "meaning", "gloss": "foot"})

    def test_a_simplified_form_without_the_c_takes_its_unicode_name(self):
        names = bc.parse_names(["2ECC;CJK RADICAL SIMPLIFIED WALK;So;0;ON;;;;;N;;;;;"])
        self.assertEqual(bc.radical_names({"\u2ecc": "辶"}, names), {"辶": "walk"})

    def test_a_form_whose_equivalent_has_a_meaning_keeps_it(self):
        self.assertEqual(row(self.db, "笔")[1]["⺮"]["equivalent"], "竹")

    def test_a_form_with_no_name_match_stays_shape_only(self):
        self.assertEqual(row(self.db, "劲")[1]["⺈"], {"part": "⺈", "equivalent": "刀", "role": "shape"})

    def test_stand_ins_pair_a_form_with_the_kangxi_radical_of_the_same_name(self):
        names = bc.parse_names(["2EAE;CJK RADICAL BAMBOO;So;0;ON;;;;;N;;;;;", "2F75;KANGXI RADICAL BAMBOO;So;0;ON;<compat> 7AF9;;;;N;;;;;",
                                "2E8C;CJK RADICAL SMALL ONE;So;0;ON;;;;;N;;;;;", "4E00;<CJK Ideograph, First>;Lo;0;L;;;;;N;;;;;"])
        equivalents = {"⺮": "\U000256d7", "\u2f75": "竹", "\u2e8c": "小"}
        self.assertEqual(bc.stand_ins(equivalents, names), {"⺮": "竹"})  # no Kangxi radical named SMALL ONE

    def test_equivalents_are_read_from_the_unicode_file_without_strokes(self):
        self.assertEqual(bc.parse_equivalents(["2EAE       ; 7AF9  #     CJK RADICAL BAMBOO", "31D0 ; 4E00 # CJK STROKE H", "2E8C..2E8D ; 5C0F # c"]),
                         {"⺮": "竹", "\u2e8c": "小", "\u2e8d": "小"})

    def test_no_row_for_a_five_digit_part(self):
        self.assertIsNone(row(self.db, "怎"))

    def test_no_row_for_a_character_cjk_decomp_lacks(self):
        self.assertIsNone(row(self.db, "你"))

    def test_sound_when_a_reading_of_the_part_has_the_final(self):
        _, by, _ = row(self.db, "清")
        self.assertEqual(by["青"], {"part": "青", "role": "sound", "reading": "qīng"})  # not the surname Qīng
        self.assertEqual(row(self.db, "河")[1]["可"]["role"], "sound")  # hé / kě: final e

    def test_sound_ignores_the_tone_and_any_reading_counts(self):
        # 好 (hǎo, hào) and 女 (nǚ) share no final
        self.assertEqual(row(self.db, "好")[1]["女"]["role"], "meaning")
        # 字 zì and 子 zǐ: same final, different tone
        self.assertEqual(row(self.db, "字")[1]["子"], {"part": "子", "role": "sound", "reading": "zǐ"})
        # 忆 yì and 乙 yǐ: y-initial finals agree
        self.assertEqual(row(self.db, "忆")[1]["乙"]["role"], "sound")

    def test_meaning_is_the_cedict_gloss(self):
        self.assertEqual(row(self.db, "好")[1]["子"], {"part": "子", "role": "meaning", "gloss": "son"})

    def test_meaning_follows_variant_and_kangxi_radical_entries(self):
        self.assertEqual(row(self.db, "他")[1]["亻"], {"part": "亻", "role": "meaning", "gloss": "person"})
        self.assertEqual(row(self.db, "忙")[1]["忄"], {"part": "忄", "role": "meaning", "gloss": "heart"})

    def test_a_part_takes_the_meaning_of_the_reading_most_words_use(self):
        self.assertEqual(row(self.db, "跟")[1]["⻊"], {"part": "⻊", "equivalent": "足", "role": "meaning", "gloss": "foot"})
        self.assertEqual(dict(self.db.execute("SELECT part, meaning FROM parts"))["足"], "foot")

    def test_a_kangxi_radical_part_takes_its_unicode_name_others_the_usual_reading(self):
        self.assertEqual(row(self.db, "厅")[1]["厂"]["gloss"], "cliff")  # not "factory"
        self.assertEqual(row(self.db, "顶")[1]["页"]["gloss"], "leaf")  # not "page"
        self.assertEqual(dict(self.db.execute("SELECT part, meaning FROM parts"))["足"], "foot")  # not "excessive"
        self.assertEqual(row(self.db, "造")[1]["句"]["gloss"], "sentence")  # jù is in two words, gōu in none

    def test_a_single_reading_part_and_a_tie_keep_the_first_entry(self):
        self.assertEqual(row(self.db, "好")[1]["子"]["gloss"], "son")  # one reading
        # 好: hǎo in 你好, hào in 爱好: a tie
        d = bc.Dictionary(self.db)
        self.assertEqual(d.readings["好"], ["hǎo", "hào"])
        self.assertEqual(d.gloss("好"), "good")
        self.assertEqual(d.readings["足"], ["zú", "jù"])

    def test_a_neutral_tone_use_does_not_make_the_usual_reading(self):
        d = bc.Dictionary(self.db)
        self.assertEqual(d.gloss("儿"), "child")  # r is in two words, ér in one
        self.assertEqual(d.readings["儿"], ["ér", "r"])
        self.assertTrue(bc.is_toned("zǐ") and not bc.is_toned("zi") and not bc.is_toned("r"))

    def test_a_quoted_radical_gives_its_word_and_a_pure_cross_reference_is_skipped(self):
        self.assertEqual(row(self.db, "清")[1]["氵"]["gloss"], "water")
        parts = dict(self.db.execute("SELECT part, meaning FROM parts"))
        self.assertEqual(parts["宀"], "roof")

    def test_a_gloss_is_the_first_meaning_without_parenthesised_notes(self):
        self.assertEqual(row(self.db, "好")[1]["子"]["gloss"], "son")
        self.assertEqual(dict(self.db.execute("SELECT part, meaning FROM parts"))["口"], "mouth")

    def test_shape_when_no_sound_and_no_gloss(self):
        _, by, _ = row(self.db, "忙")
        self.assertEqual(by["亡"]["role"], "meaning")  # máng (ang) and wáng (uang) do not share a final
        self.assertEqual(row(self.db, "也")[1]["丨"], {"part": "丨", "role": "shape"})

    def test_a_part_with_no_dictionary_entry_is_shape(self):
        self.assertEqual(row(self.db, "也")[1]["乜"]["role"], "shape")


class FinalTests(unittest.TestCase):
    def test_finals(self):
        for syllable, expected in [("qīng", "ing"), ("jū", "ü"), ("yuè", "üe"), ("wǒ", "uo"), ("yī", "i"), ("yǒu", "iu"),
                                   ("liú", "iu"), ("wéi", "ui"), ("guī", "ui"), ("zhōng", "ong"), ("yòng", "iong"),
                                   ("ér", "er"), ("nǚ", "ü"), ("shuǐ", "ui"), ("yān", "ian")]:
            self.assertEqual(bc.final(syllable), expected, syllable)


class PartsTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.db = written()

    def test_ranked_by_words_containing_it_then_examples_by_word_order(self):
        # 子 is a part of 好 (word 0) and 字 (word 3); 氵 of 清 and 河; 女 only of 好.
        parts = {p: (r, e) for p, r, e in self.db.execute("SELECT part, rank, examples FROM parts")}
        self.assertEqual(parts["子"], (1, "好字"))
        self.assertEqual(parts["氵"][1], "清河")
        self.assertLess(parts["子"][0], parts["女"][0])

    def test_a_word_counts_once_and_strokes_are_not_parts(self):
        self.assertIsNone(self.db.execute("SELECT 1 FROM parts WHERE part = '㇑'").fetchone())
        ranks = [r for (r,) in self.db.execute("SELECT rank FROM parts ORDER BY rank")]
        self.assertEqual(ranks, list(range(1, len(ranks) + 1)))

    def test_only_the_first_5000_words_count(self):
        path = dictionary()
        with mock.patch.object(bc, "RANKED_WORDS", 1), contextlib.redirect_stdout(io.StringIO()):
            bc.write(path, DECOMP, EQUIVALENTS, STAND_INS, bc.radical_names(KANGXI, NAMES))
        db = sqlite3.connect(path)
        self.assertEqual({p for (p,) in db.execute("SELECT part FROM parts")}, {"女", "子"})  # 好 alone


class ExistingTablesTests(unittest.TestCase):
    def test_other_tables_are_left_alone_and_a_rerun_replaces_ours(self):
        path = dictionary()
        db = sqlite3.connect(path)
        before = db.execute("SELECT * FROM entries ORDER BY id").fetchall(), db.execute("SELECT * FROM word_order").fetchall()
        db.close()
        for _ in range(2):
            with contextlib.redirect_stdout(io.StringIO()):
                bc.write(path, DECOMP, EQUIVALENTS, STAND_INS, bc.radical_names(KANGXI, NAMES))
        db = sqlite3.connect(path)
        after = db.execute("SELECT * FROM entries ORDER BY id").fetchall(), db.execute("SELECT * FROM word_order").fetchall()
        self.assertEqual(before, after)
        self.assertEqual(db.execute("SELECT COUNT(*) FROM characters WHERE character = '好'").fetchone()[0], 1)


class LockTests(unittest.TestCase):
    def test_the_pinned_download_is_checked(self):
        with tempfile.TemporaryDirectory() as folder:
            lock = Path(folder) / "lock"
            lock.write_text(json.dumps({"sha256": hashlib.sha256(b"a:a(b)\n").hexdigest()}))
            file = Path(folder) / "c.txt"
            with mock.patch.object(bc, "LOCK", lock):
                file.write_bytes(b"a:a(b)\n")
                self.assertEqual(bc.load(file, lock), ["a:a(b)"])
                file.write_bytes(b"a:a(c)\n")
                with self.assertRaisesRegex(bc.DecompUnavailable, "pins"):
                    bc.load(file, lock)
                with self.assertRaisesRegex(bc.DecompUnavailable, "missing"):
                    bc.load(Path(folder) / "absent.txt", lock)

    def test_the_equivalents_lock_pins_a_versioned_url(self):
        lock = json.loads(bc.EQUIVALENT_LOCK.read_text())
        self.assertIn(lock["version"], lock["url"])
        self.assertEqual(len(lock["sha256"]), 64)

    def test_the_names_lock_pins_a_versioned_url(self):
        lock = json.loads(bc.NAMES_LOCK.read_text())
        self.assertIn(lock["version"], lock["url"])
        self.assertEqual(lock["version"], json.loads(bc.EQUIVALENT_LOCK.read_text())["version"])

    def test_the_lock_names_the_commit_in_its_url(self):
        lock = json.loads(bc.LOCK.read_text())
        self.assertIn(lock["commit"], lock["url"])
        self.assertEqual(len(lock["sha256"]), 64)


class BundledCoverageTests(unittest.TestCase):
    """Story 1: every Han character of the first 5,000 words has a breakdown unless the build's rule hides it."""

    def test_the_shipped_table_covers_exactly_what_the_rule_shows(self):
        if not (bc.CACHE.exists() and bc.build_dict.OUT.exists()):
            self.skipTest("needs tools/.cache/cjk-decomp.txt and the built dictionary")
        table = bc.parse(bc.load())  # a radical form is a character: only a bare stroke or a five-digit node hides
        db = sqlite3.connect(bc.build_dict.OUT)
        words = [w for (w,) in db.execute(f"SELECT word FROM word_order ORDER BY rank LIMIT {bc.RANKED_WORDS}")]
        characters = {c for w in words for c in w if bc.is_han(c)}
        shown = {c for c in characters if c in table and not bc.shows_no_breakdown(table[c][1])}
        have = {c for (c,) in db.execute("SELECT character FROM characters")} & characters
        self.assertEqual(characters - set(table), set())
        self.assertEqual(have, shown)


if __name__ == "__main__":
    unittest.main()
