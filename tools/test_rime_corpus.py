"""Tests for tools/rime_corpus.py: python3 -m unittest discover -s tools -p 'test_*.py'"""
import unittest

import build_rime_dict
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


class WeightOrderTests(unittest.TestCase):
    def test_no_alternative_reading_outranks_a_real_reading(self):
        real = set(build_rime_dict.words()[0])
        rows = build_rime_dict.entries()
        weakest_real = {}
        for text, code, weight in rows:
            if (text, code) in real:
                weakest_real[code] = min(weakest_real.get(code, weight), weight)
        for text, code, weight in rows:
            if (text, code) not in real and code in weakest_real:
                self.assertLess(weight, weakest_real[code], f"{text} {code}")


@unittest.skipUnless(rime_corpus.CORPUS.exists(),
                     f"{rime_corpus.CORPUS.relative_to(rime_corpus.ROOT)} is missing and tools/test.sh could not download it (offline?)")
class FitTests(unittest.TestCase):
    def test_the_fit_split_is_apart_from_what_the_model_counts_and_from_the_test_sentences(self):
        sentences = rime_corpus.sentence_runs()
        rest, fit = rime_corpus.fit_split(sentences)
        self.assertEqual(len(rest) + len(fit), len(sentences))
        self.assertTrue(fit)
        rest_ids = {id(s) for s in rest}
        self.assertTrue(all(id(s) not in rest_ids for s in fit))
        exact, _ = rime_corpus.held_out()
        scored = {text for _, text in build_rime_dict.fit_sentences(fit)}
        self.assertTrue(scored)
        self.assertEqual(scored & exact, set())

    def test_no_training_run_contains_a_test_phrase_or_equals_a_test_sentence_or_word(self):
        # Read the three files here, not through held_out(), so dropping any of them from it fails this test.
        def column(name):
            lines = (rime_corpus.FIXTURES / f"{name}.tsv").read_text().splitlines()
            return {line.split("\t")[1].strip() for line in lines}
        phrases, words, sentences = column("phrases"), column("words"), column("sentences")
        self.assertGreater(len(phrases), 50)
        self.assertGreater(len(words), 50)
        self.assertGreater(len(sentences), 50)
        for runs in rime_corpus.sentence_runs():
            for run in runs:
                self.assertNotIn(run, words)
                self.assertNotIn(run, sentences)
                self.assertFalse(any(p in run for p in phrases), run)

    def test_a_fit_sentence_is_typed_as_pinyin_letters(self):
        _, fit = rime_corpus.fit_split(rime_corpus.sentence_runs())
        for letters, text in build_rime_dict.fit_sentences(fit):
            self.assertRegex(letters, r"^[a-z]+$")
            self.assertGreaterEqual(len(letters), len(text))


if __name__ == "__main__":
    unittest.main()
