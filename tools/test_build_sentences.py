"""Tests for tools/build_sentences.py (no network, no swift): python3 -m unittest discover -s tools -p 'test_*.py'"""
import contextlib
import io
import sqlite3
import tempfile
import unittest
from pathlib import Path

import build_sentences

ROWS = [("101", "我喜欢猫。"), ("102", "今天天气很好！"), ("103", "龘龘龘龘龘"), ("104", "他在看书。")]


class BankTests(unittest.TestCase):
    def build(self, tool, segment=lambda dictionary, lines: [[] for _ in lines]):
        folder = Path(tempfile.mkdtemp())
        out = folder / "sentences.sqlite"
        with contextlib.redirect_stdout(io.StringIO()) as printed:
            build_sentences.build(folder / "cedict.sqlite", ROWS, out, tool, segment)
        return sqlite3.connect(out), printed.getvalue()

    def test_the_bank_holds_exactly_the_sentences_the_tool_passes_with_their_id_and_score(self):
        seen = {}

        def tool(dictionary, corpus):
            seen["corpus"] = corpus.read_text(encoding="utf-8").splitlines()
            return [("102", 7.25, "今天天气很好！"), ("101", 6.5, "我喜欢猫。"), ("104", 6.0, "他在看书。")]  # 103 is below its line

        db, _ = self.build(tool)
        self.assertEqual(seen["corpus"], [f"{i}\t{t}" for i, t in ROWS])
        self.assertEqual(db.execute("SELECT id, text, score FROM sentences ORDER BY id").fetchall(),
                         [(101, "我喜欢猫。", 6.5), (102, "今天天气很好！", 7.25), (104, "他在看书。", 6.0)])
        self.assertEqual(db.execute("SELECT name FROM sqlite_master WHERE type = 'table'").fetchall(),
                         [("sentences",), ("sentence_words",)])

    def test_a_row_cut_into_sentences_keeps_its_id_on_each_and_a_repeated_text_is_kept_once(self):
        def tool(dictionary, corpus):  # 101 was cut in two; 104 repeats a sentence of it, and 103 repeats 104
            return [("101", 6.5, "我喜欢猫。"), ("101", 6.0, "他在看书。"), ("104", 6.0, "他在看书。"), ("103", 6.0, "他在看书。")]

        db, _ = self.build(tool)
        self.assertEqual(db.execute("SELECT id, text FROM sentences ORDER BY rowid").fetchall(),
                         [(101, "我喜欢猫。"), (101, "他在看书。")])

    def test_each_han_word_the_segmenter_cuts_is_indexed_on_its_sentence_number_and_nothing_else(self):
        seen = {}

        def tool(dictionary, corpus):
            return [("101", 6.5, "我喜欢猫。"), ("102", 7.25, "什么，什么！")]

        def segment(dictionary, lines):  # the kit's cut: punctuation and Latin are words of its own there
            seen["lines"] = lines
            return [["我", "喜欢", "猫", "。"], ["什么", "，", "什么", "！", "ok", "3"]]

        db, _ = self.build(tool, segment)
        self.assertEqual(seen["lines"], ["我喜欢猫。", "什么，什么！"])  # the sentences kept, in n order
        self.assertEqual(db.execute("SELECT n, text FROM sentences ORDER BY n").fetchall(), [(1, "我喜欢猫。"), (2, "什么，什么！")])
        self.assertEqual(db.execute("SELECT word, n FROM sentence_words ORDER BY word, n").fetchall(),
                         sorted([("我", 1), ("喜欢", 1), ("猫", 1), ("什么", 2)]))
        plan = " ".join(row[3] for row in db.execute("EXPLAIN QUERY PLAN SELECT n FROM sentence_words WHERE word = '什么'"))
        self.assertIn("PRIMARY KEY", plan)  # a lookup of one word is an index search, not a scan

    def test_the_build_prints_the_size(self):
        _, printed = self.build(lambda *_: [("101", 1.0, "我喜欢猫。")])
        self.assertIn("1 sentences from 4 corpus rows", printed)
        self.assertIn("MiB", printed)

    def test_an_id_the_corpus_lacks_is_an_error(self):
        with self.assertRaises(SystemExit):
            self.build(lambda *_: [("999", 1.0, "我喜欢猫。")])


if __name__ == "__main__":
    unittest.main()
