"""Tests for tools/rime_corpus.py: python3 -m unittest discover -s tools -p 'test_*.py'"""
import functools
import json
import sqlite3
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import build_dict
import build_rime_dict
import rime_corpus


class ConverterTests(unittest.TestCase):
    def convert(self, text):
        return rime_corpus.converter().convert(text)

    def test_traditional_text_becomes_standard_simplified_by_phrase_not_by_character(self):
        # A per-character table left 麽 and 於 in place and made 妳 into 奶.
        for traditional, simplified in [("什麽", "什么"), ("置身於這裡", "置身于这里"), ("頭髮", "头发"), ("乾淨的幹部", "干净的干部"),
                                        ("我不知道應該說什麼", "我不知道应该说什么"), ("那是因為妳是女生", "那是因为妳是女生")]:
            self.assertEqual(self.convert(traditional), simplified)

    def test_a_word_that_is_standard_in_simplified_text_is_kept(self):
        self.assertEqual(self.convert("著名的作家"), "著名的作家")

    def test_text_that_is_already_simplified_comes_back_as_it_was(self):
        for text in ["什么是学习？", "我们后天去干什么。", "他住在这里,3.14!"]:
            self.assertEqual(self.convert(text), text)


class TraditionalFormTests(unittest.TestCase):
    """sentence_rows with a stand-in segmenter (no swift): the rule from the data, not a list."""
    ROWS = "1\t我看著他。\n2\t我看着他。\n3\t我喜歡貓。\n4\t著名的作家\n"

    def rows(self, words, traditional):
        corpus = Path(tempfile.mkdtemp()) / "cmn.tsv"
        corpus.write_text(self.ROWS, encoding="utf-8")
        seen = []
        with mock.patch.object(rime_corpus, "CORPUS", corpus), mock.patch.object(rime_corpus, "fetch"), \
                mock.patch.object(rime_corpus, "traditional_forms", return_value=traditional), \
                mock.patch.object(rime_corpus, "held_out", return_value=(set(), set())), \
                mock.patch.object(rime_corpus, "converter", return_value=mock.Mock(convert=lambda t: t.replace("著", "着").replace("歡", "欢").replace("貓", "猫"))):
            result = rime_corpus.sentence_rows.__wrapped__("dictionary", lambda d, lines: seen.append(lines) or [words[l] for l in lines])
        return result, seen

    def test_a_converted_line_with_a_traditional_form_is_dropped_and_simplified_lines_are_kept(self):
        words = {"我看着他。": ["我", "看", "著"], "我喜欢猫。": ["我", "喜欢", "猫"], "着名的作家": ["着名"]}
        result, seen = self.rows(words, {"著", "牠"})
        # Line 1 was converted (著 → 着) and the segmenter cuts 著 out of it: dropped. Line 2 was simplified as it came: kept
        # and never segmented. Line 3 converted with no traditional form: kept.
        self.assertEqual([i for i, _ in result], ["2", "3", "4"])
        self.assertEqual(seen, [["我看着他。", "我喜欢猫。", "着名的作家"]])


@functools.lru_cache(maxsize=None)
def table(jieba=True):
    return build_rime_dict.entries(jieba)


class WeightOrderTests(unittest.TestCase):
    def test_no_alternative_reading_outranks_a_real_reading(self):
        real = set(build_rime_dict.lexicon()[0])
        rows = table()
        weakest_real = {}
        for text, code, weight in rows:
            if (text, code) in real:
                weakest_real[code] = min(weakest_real.get(code, weight), weight)
        for text, code, weight in rows:
            if (text, code) not in real and code in weakest_real:
                self.assertLess(weight, weakest_real[code], f"{text} {code}")


class JiebaWordTests(unittest.TestCase):
    def test_a_word_only_jieba_has_is_read_from_its_characters_and_weighs_its_count(self):
        # CC-CEDICT has 喝 and 水 but not 喝水.
        cedict = {text for text, _ in build_rime_dict.words()[0]}
        self.assertNotIn("喝水", cedict)
        rows = {(text, code): weight for text, code, weight in table()}
        counts = build_dict.load_frequencies(build_dict.FREQ_CACHE)
        self.assertEqual(rows[("喝水", "he shui")], counts["喝水"])

    def test_without_jieba_no_jieba_word_is_added_and_every_jieba_word_is_added_with_it(self):
        self.assertNotIn(("喝水", "he shui"), {(t, c) for t, c, _ in table(False)})
        self.assertIn(("喝水", "he shui"), {(t, c) for t, c, _ in table()})
        cedict = {text for text, _ in build_rime_dict.words()[0]}
        added = {t for t, _, _ in table()} - {t for t, _, _ in table(False)}
        self.assertIn("布厂", added)
        self.assertGreater(len(added), 100000)
        self.assertTrue(added.isdisjoint(cedict))


class LockTests(unittest.TestCase):
    """The pin on the corpus: stand-in files, no download, no rebuild."""
    EXPORT = "1\t我看着他。\n2\t我喜欢猫。\n".encode()

    def setUp(self):
        folder = Path(tempfile.mkdtemp())
        self.corpus, self.lock = folder / "cmn.tsv", folder / "corpus.lock"
        for name, value in [("CORPUS", self.corpus), ("LOCK", self.lock)]:
            patch = mock.patch.object(rime_corpus, name, value)
            patch.start()
            self.addCleanup(patch.stop)

    def lock_for(self, data):
        self.lock.write_text(json.dumps(rime_corpus.describe(data)))

    def test_the_locked_export_is_accepted_by_fetch_and_mismatch(self):
        self.corpus.write_bytes(self.EXPORT)
        self.lock_for(self.EXPORT)
        rime_corpus.fetch()
        self.assertIsNone(rime_corpus.mismatch())
        self.assertEqual(rime_corpus.describe(self.EXPORT)["lines"], 2)

    def test_another_export_is_refused_with_both_hashes_and_how_to_refresh(self):
        self.corpus.write_bytes(self.EXPORT + "3\t他来了。\n".encode())  # a later export: one line more
        self.lock_for(self.EXPORT)
        with self.assertRaises(rime_corpus.CorpusUnavailable) as refused:
            rime_corpus.fetch()
        message = str(refused.exception)
        self.assertIn(rime_corpus.describe(self.EXPORT)["sha256"][:12], message)
        self.assertIn(rime_corpus.describe(self.corpus.read_bytes())["sha256"][:12], message)
        self.assertIn("2 lines", message)
        self.assertIn("3 lines", message)
        self.assertIn("python3 tools/rime_corpus.py --refresh", message)
        self.assertEqual(rime_corpus.mismatch(), message)

    def test_a_missing_cache_or_lock_is_refused_not_downloaded(self):
        self.lock_for(self.EXPORT)
        with mock.patch.object(rime_corpus, "download", side_effect=AssertionError("fetch must not download")):
            with self.assertRaisesRegex(rime_corpus.CorpusUnavailable, "is missing.*--refresh"):
                rime_corpus.fetch()
            self.corpus.write_bytes(self.EXPORT)
            self.lock.unlink()
            with self.assertRaisesRegex(rime_corpus.CorpusUnavailable, "corpus.lock is missing.*--refresh"):
                rime_corpus.fetch()

    def test_every_build_that_reads_the_corpus_is_refused_through_sentence_rows(self):
        self.corpus.write_bytes(self.EXPORT)
        self.lock_for(b"another export")
        with self.assertRaisesRegex(rime_corpus.CorpusUnavailable, "--refresh"):
            rime_corpus.sentence_rows.__wrapped__("dictionary", lambda d, lines: self.fail("read the corpus"))

    def test_refresh_downloads_writes_the_lock_then_rebuilds_in_order_and_the_corpus_is_accepted_after(self):
        self.corpus.write_bytes(b"an older export")
        self.lock_for(b"an older export")
        steps = []

        def rebuild(step, seconds):
            self.assertEqual(rime_corpus.describe(self.EXPORT)["sha256"], json.loads(self.lock.read_text())["sha256"])
            self.assertEqual(self.corpus.read_bytes(), self.EXPORT)
            self.assertGreater(seconds, 0)
            steps.append(step[0])

        rime_corpus.refresh(get=lambda: self.EXPORT, rebuild=rebuild, install=lambda: None)
        self.assertEqual(steps, [step[0] for step in rime_corpus.REBUILD])
        for reader in ["build_rime_grammar", "build_rime_dict", "build_sentences", "build_dict"]:
            self.assertTrue(any(reader in step for step in steps), reader)
        self.assertEqual(json.loads(self.lock.read_text())["lines"], 2)
        self.assertIsNone(rime_corpus.mismatch())

    def test_a_failed_rebuild_step_puts_the_cache_and_the_lock_back(self):
        old = b"an older export"
        self.corpus.write_bytes(old)
        self.lock_for(old)
        before = self.lock.read_text()
        calls = []

        def rebuild(step, seconds):
            calls.append(step[0])
            if len(calls) == 2:
                raise rime_corpus.CorpusUnavailable("no OpenCC")

        with self.assertRaises(rime_corpus.CorpusUnavailable):
            rime_corpus.refresh(get=lambda: self.EXPORT, rebuild=rebuild, install=lambda: None)
        self.assertEqual(len(calls), 2)
        self.assertEqual(self.corpus.read_bytes(), old)
        self.assertEqual(self.lock.read_text(), before)

    def test_a_failed_rebuild_with_no_cache_before_leaves_none(self):
        def rebuild(step, seconds):
            raise rime_corpus.CorpusUnavailable("failed")

        with self.assertRaises(rime_corpus.CorpusUnavailable):
            rime_corpus.refresh(get=lambda: self.EXPORT, rebuild=rebuild, install=lambda: None)
        self.assertFalse(self.corpus.exists())
        self.assertFalse(self.lock.exists())

    def test_the_converter_is_installed_before_anything_is_downloaded_or_written(self):
        old = b"an older export"
        self.corpus.write_bytes(old)
        self.lock_for(old)
        before = self.lock.read_text()

        def no_install():
            raise rime_corpus.CorpusUnavailable("installing opencc failed")

        with self.assertRaises(rime_corpus.CorpusUnavailable):
            rime_corpus.refresh(get=lambda: self.fail("downloaded"), rebuild=lambda *a: self.fail("rebuilt"), install=no_install)
        self.assertEqual(self.corpus.read_bytes(), old)
        self.assertEqual(self.lock.read_text(), before)

    def test_a_failed_download_leaves_the_cache_and_the_lock_as_they_were(self):
        self.corpus.write_bytes(self.EXPORT)
        self.lock_for(self.EXPORT)
        before = self.lock.read_text()

        def offline():
            raise rime_corpus.CorpusUnavailable("download failed")

        with self.assertRaises(rime_corpus.CorpusUnavailable):
            rime_corpus.refresh(get=offline, rebuild=lambda *a: self.fail("rebuilt"), install=lambda: None)
        self.assertEqual(self.corpus.read_bytes(), self.EXPORT)
        self.assertEqual(self.lock.read_text(), before)

    def test_the_committed_lock_names_a_sha256_and_a_line_count(self):
        locked = json.loads((rime_corpus.ROOT / "tools" / "corpus.lock").read_text())
        self.assertRegex(locked["sha256"], r"^[0-9a-f]{64}$")
        self.assertGreater(locked["lines"], 80000)


class FitTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        rime_corpus.fetch()  # a missing or different corpus is an error with the lock message, never a skip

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

    def test_sentences_are_the_runs_sentences_as_whole_simplified_text(self):
        texts, runs = rime_corpus.sentences(), rime_corpus.sentence_runs()
        self.assertEqual(len(texts), len(runs))
        self.assertTrue(all(rime_corpus.HAN_RUN.findall(t) == r for t, r in zip(texts, runs)))
        exact, _ = rime_corpus.held_out()
        self.assertEqual(set(texts) & exact, set())
        self.assertTrue(any(not t.isalnum() for t in texts))  # punctuation is kept: the kit segments the whole text

    def test_no_sentence_keeps_the_traditional_form_of_what_the_old_character_table_left_behind(self):
        # 什麽 was in 2,272 sentences of the bank (a character table made it 什麽, not 什么).
        texts = rime_corpus.sentences()
        self.assertEqual([t for t in texts if "麽" in t], [])
        self.assertTrue(any("什么" in t for t in texts))

    def test_no_converted_bank_sentence_has_a_traditional_form_whose_simplified_form_differs(self):
        # 著 for 着 (about 800 lines), 牠, 於: the kit's segmenter, the dictionary's traditional forms, the shipped bank.
        # A sentence Tatoeba already had in simplified (its row OpenCC did not change) is kept as it is, 著 or 么 included.
        rows = dict(line.split("\t")[::2] for line in rime_corpus.CORPUS.read_text().splitlines())
        convert = rime_corpus.converter().convert
        bank = [t for i, t in sqlite3.connect(build_dict.OUT.with_name("sentences.sqlite")).execute("SELECT id, text FROM sentences")
                if convert(rows[str(i)]) != rows[str(i)]]
        self.assertGreater(len(bank), 20000)
        traditional = rime_corpus.traditional_forms(build_dict.OUT)
        self.assertTrue({"著", "牠", "於"} <= traditional)
        found = [(t, w) for t, words in zip(bank, rime_corpus.segment_tool(build_dict.OUT, bank))
                 for w in traditional.intersection(words)]
        self.assertEqual(found[:5], [])

    def test_a_fit_sentence_is_typed_as_pinyin_letters(self):
        _, fit = rime_corpus.fit_split(rime_corpus.sentence_runs())
        for letters, text in build_rime_dict.fit_sentences(fit):
            self.assertRegex(letters, r"^[a-z]+$")
            self.assertGreaterEqual(len(letters), len(text))


if __name__ == "__main__":
    unittest.main()
