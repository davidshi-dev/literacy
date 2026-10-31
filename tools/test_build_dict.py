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


def built(levels):
    path = Path(tempfile.mkdtemp()) / "d.sqlite"
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        build_dict.build(iter(CEDICT), path, levels=levels)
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
