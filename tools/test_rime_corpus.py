"""Tests for tools/rime_corpus.py: python3 -m unittest discover -s tools -p 'test_*.py'"""
import unittest

import rime_corpus


class SimplifierTests(unittest.TestCase):
    def test_traditional_characters_become_simplified(self):
        to_simplified = rime_corpus.simplifier()
        self.assertEqual("".join(to_simplified.get(c, c) for c in "學習體"), "学习体")

    def test_a_character_that_is_already_simplified_is_left_alone(self):
        # CC-CEDICT also lists 么 as the traditional form of 幺, which turned 什么 into 什幺.
        to_simplified = rime_corpus.simplifier()
        for c in "么宁沈著覆夥":
            self.assertNotIn(c, to_simplified)

    def test_no_simplified_character_is_remapped(self):
        import sqlite3
        db = sqlite3.connect(rime_corpus.DICTIONARY)
        simplified = {s for (s,) in db.execute("SELECT simplified FROM entries WHERE length(simplified) = 1")}
        self.assertEqual(simplified & set(rime_corpus.simplifier()), set())


if __name__ == "__main__":
    unittest.main()
