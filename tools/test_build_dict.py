"""Tests for the level join in tools/build_dict.py (no network): python3 -m unittest discover -s tools -p 'test_*.py'"""
import contextlib
import io
import sqlite3
import tempfile
import unittest
import unittest.mock
from pathlib import Path

import build_dict

CEDICT = [
    "#! date=2026-01-01\n",
    "愛好 爱好 [ai4 hao4] /hobby/\n",
    "行 行 [hang2] /row/\n",
    "行 行 [xing2] /to walk/\n",
    "龘 龘 [da2] /dragon/\n",
    "猫 猫 [mao1] /cat/\n",
]
LEVELS_CSV = """ID,Simplified,Traditional,Pinyin,POS,Level
L1-0001,爱好,愛好,àihào,V/N,1
L2-0001,行,行,xíng,V,2
L5-0001,行,行,háng,N,5
L7-0001,龘,龘,dá,N,7-9
L7-0002,不在词典,不在詞典,bú,N,7-9
"""


def built(levels, themes=None):
    path = Path(tempfile.mkdtemp()) / "d.sqlite"
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        build_dict.build(iter(CEDICT), path, levels=levels, themes=themes)
    return sqlite3.connect(path), out.getvalue()


class LevelTests(unittest.TestCase):
    def setUp(self):
        csv_path = Path(tempfile.mkdtemp()) / "levels.csv"
        csv_path.write_text(LEVELS_CSV, encoding="utf-8")
        self.levels = build_dict.load_levels(csv_path)
        self.db, self.output = built(self.levels)

    def levels_of(self, word):
        return [l for (l,) in self.db.execute("SELECT hsk_level FROM entries WHERE simplified = ?", (word,))]

    def test_the_band_7_to_9_is_level_7(self):
        self.assertEqual(self.levels_of("龘"), [7])

    def test_a_word_at_two_levels_has_the_lower_on_every_row(self):
        self.assertEqual(self.levels_of("行"), [2, 2])

    def test_a_word_not_on_the_list_has_none(self):
        self.assertEqual(self.levels_of("爱好"), [1])
        self.assertEqual(self.levels_of("猫"), [None])

    def test_a_list_word_the_dictionary_lacks_is_counted_in_the_output(self):
        self.assertIn("1 of 4 level-list words are not in the dictionary", self.output)

    def test_the_source_is_recorded(self):
        meta = lambda db: dict(db.execute("SELECT key, value FROM meta"))["level_source"]
        self.assertEqual(meta(self.db), "hsk30 (ivankra/hsk30)")
        self.assertEqual(meta(built({})[0]), "none")


class ThemeTests(unittest.TestCase):
    def setUp(self):
        tsv = Path(tempfile.mkdtemp()) / "themes.tsv"
        tsv.write_text("theme\tword\nfood\t爱好\nfood\t猫\npets\t猫\npets\t不在词典\n", encoding="utf-8")
        self.db, self.output = built({}, build_dict.load_themes(tsv))

    def test_a_word_in_two_themes_has_a_row_in_each_and_theme_names_keep_file_order(self):
        rows = self.db.execute("SELECT theme FROM themes WHERE word = '猫' ORDER BY rowid").fetchall()
        self.assertEqual(rows, [("food",), ("pets",)])
        names = self.db.execute("SELECT theme FROM themes GROUP BY theme ORDER BY MIN(rowid)").fetchall()
        self.assertEqual(names, [("food",), ("pets",)])

    def test_a_theme_word_the_dictionary_lacks_is_counted_in_the_output(self):
        self.assertIn("1 of 3 theme-list words are not in the dictionary", self.output)

    def test_the_source_is_recorded(self):
        source = lambda db: dict(db.execute("SELECT key, value FROM meta"))["theme_source"]
        self.assertEqual(source(self.db), "tools/themes/zh-Hans.tsv (ours)")
        self.assertEqual(source(built({})[0]), "none")


class SentenceLineTests(unittest.TestCase):
    def setUp(self):
        self.db, _ = built({})
        self.path = Path(self.db.execute("PRAGMA database_list").fetchone()[2])

    def test_the_tool_scores_the_corpus_one_sentence_per_line_and_its_line_is_stored(self):
        seen = {}

        def tool(dictionary, corpus):
            seen["dictionary"], seen["corpus"] = dictionary, corpus.read_text(encoding="utf-8").splitlines()
            return [1.5, 1234.5]

        with contextlib.redirect_stdout(io.StringIO()):
            build_dict.write_sentence_line(self.path, ["我喜欢猫。", "今天天气很好！"], tool)
        self.assertEqual(seen, {"dictionary": self.path, "corpus": ["我喜欢猫。", "今天天气很好！"]})
        db = sqlite3.connect(self.path)
        self.assertEqual(db.execute("SELECT value FROM meta WHERE key = 'sentence_lines'").fetchall(),
                         [("[1.5, 1234.5]",)])

    def test_a_second_run_replaces_the_lines_and_leaves_every_other_row(self):
        before = dict(self.db.execute("SELECT key, value FROM meta"))
        with contextlib.redirect_stdout(io.StringIO()):
            build_dict.write_sentence_line(self.path, ["a"], lambda *_: [1.0])
            build_dict.write_sentence_line(self.path, ["a"], lambda *_: [2.0, 3.0])
        after = dict(sqlite3.connect(self.path).execute("SELECT key, value FROM meta"))
        self.assertEqual(after.pop("sentence_lines"), "[2.0, 3.0]")
        self.assertEqual(after, before)


ORDER_CEDICT = [
    "#! date=2026-01-01\n",
    "常 常 [chang2] /often/\n",
    "稀 稀 [xi1] /sparse/\n",
    "高 高 [gao1] /high/\n",
    "甲 甲 [jia3] /first/\n",
    "乙 乙 [yi3] /second/\n",
    "乙 乙 [yi4] /second, again/\n",
    "丙 丙 [bing3] /third/\n",
    "丁 丁 [ding1] /fourth/\n",
    "戊 戊 [wu4] /fifth/\n",
    "龘 龘 [da2] /dragon/\n",
]
ORDER_LEVELS = {"高": 2, "甲": 1, "乙": 1, "稀": 7, "龘": 7}
ORDER_FREQUENCIES = {"常": 900, "高": 50, "甲": 10, "乙": 40, "丙": 60, "丁": 60, "稀": 5}


class WordOrderTests(unittest.TestCase):
    def setUp(self):
        path = Path(tempfile.mkdtemp()) / "d.sqlite"
        self.out = io.StringIO()
        with contextlib.redirect_stdout(self.out):
            build_dict.build(iter(ORDER_CEDICT), path, ORDER_FREQUENCIES, ORDER_LEVELS)
        self.path = path
        self.db = sqlite3.connect(path)

    def order(self):
        return [w for _, w in self.db.execute("SELECT rank, word FROM word_order ORDER BY rank")]

    def test_level_ascending_then_frequency_then_entry_order_and_none_after_the_highest(self):
        # level 1: 乙 (40) before 甲 (10); level 2: 高; level 7: 稀 (5) before 龘 (none); no level: by frequency,
        # 常 (900), then 丙 and 丁 (60 each, dictionary order)
        self.assertEqual(self.order(), list("乙甲高稀龘常丙丁"))

    def test_a_word_with_a_level_but_no_frequency_is_in_and_one_with_neither_is_not(self):
        self.assertIn("龘", self.order())
        self.assertNotIn("戊", self.order())

    def test_every_word_once_with_ranks_from_1(self):
        words = self.order()
        self.assertEqual(len(words), len(set(words)))
        self.assertEqual([r for (r,) in self.db.execute("SELECT rank FROM word_order ORDER BY rank")],
                         list(range(1, len(words) + 1)))

    def test_the_build_prints_the_row_count_and_the_file_size(self):
        self.assertRegex(self.out.getvalue(), r"word_order: 8 words, [\d.]+ MiB")

    def test_the_order_is_rewritten_on_an_existing_file(self):
        self.db.execute("DROP TABLE word_order")
        self.db.commit()
        with contextlib.redirect_stdout(io.StringIO()):
            build_dict.write_word_order(self.path)
        self.assertEqual(self.order(), list("乙甲高稀龘常丙丁"))


class SourceTests(unittest.TestCase):
    def test_no_source_given_does_not_fall_back_to_a_cached_file(self):
        out = Path(tempfile.mkdtemp()) / "d.sqlite"
        with unittest.mock.patch("sys.argv", ["build_dict.py", "--output", str(out)]):
            with self.assertRaises(SystemExit) as raised:
                build_dict.main()
        self.assertIn("no source", str(raised.exception))
        self.assertFalse(out.exists())


if __name__ == "__main__":
    unittest.main()
