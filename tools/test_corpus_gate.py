"""How tools/test.sh treats the pinned corpus (docs/testing.md "The Tatoeba corpus is pinned"), with no swift and no simulator.

unit_main is cut out of the real script and run in a temp tree holding the real rime_corpus.py and corpus.lock, a stub swift
a stand-in OpenCC and a probe test that prints CORPUS_OPTIONAL. The pinned export is copied from CORPUS_SOURCE (default: the main checkout's
cache) for the present and stale cases; without it those two are skipped.
"""
import os
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import rime_corpus
import test_rime_corpus

TOOLS = Path(__file__).resolve().parent
PINNED = Path(os.environ.get("CORPUS_SOURCE") or rime_corpus.CORPUS)
if not PINNED.exists():
    common = subprocess.run(["git", "rev-parse", "--path-format=absolute", "--git-common-dir"], cwd=TOOLS,
                            capture_output=True, text=True, check=True).stdout.strip()
    PINNED = Path(common).parent / "tools" / ".cache" / "corpora" / "cmn.tsv"


class UnitMainCorpusTests(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp, True)
        t = self.tmp / "tools"
        (t / ".cache" / "corpora").mkdir(parents=True)
        (self.tmp / "build").mkdir()
        (self.tmp / "Packages" / "LiteracyKit").mkdir(parents=True)
        for name in ("rime_corpus.py", "corpus.lock", "bounded.sh"):
            shutil.copy(TOOLS / name, t / name)
        (t / ".cache" / "py").mkdir()  # a stand-in OpenCC: the install never touches the network
        (t / ".cache" / "py" / "opencc.py").write_text("class OpenCC:\n    def __init__(self, c): pass\n")
        (t / "test_probe.py").write_text(
            "import os, unittest\nclass P(unittest.TestCase):\n"
            "    def test_p(self): print('CORPUS_OPTIONAL=[%s]' % os.environ.get('CORPUS_OPTIONAL', ''))\n")
        bin = self.tmp / "bin"
        bin.mkdir()
        (bin / "swift").write_text("#!/bin/sh\nexit 0\n")
        (bin / "swift").chmod(0o755)
        script = (TOOLS / "test.sh").read_text()
        self.unit_main = re.search(r"^unit_main\(\) \{\n.*?^\}\n", script, re.S | re.M).group(0)
        self.corpus = t / ".cache" / "corpora" / "cmn.tsv"

    def run_unit_main(self, what):
        harness = f'. tools/bounded.sh\nWHAT={what}\n{self.unit_main}\nunit_main; echo "rc=$?"\n'
        r = subprocess.run(["sh", "-c", harness], cwd=self.tmp, capture_output=True, text=True, timeout=300,
                           env=dict(os.environ, PATH=f"{self.tmp}/bin:{os.environ['PATH']}"))
        rc = int(re.search(r"rc=(\d)", r.stdout).group(1))
        return rc, r.stdout, (self.tmp / "build" / "unit-corpus-skip.txt")

    def pinned(self):
        if not PINNED.exists():
            self.skipTest("no pinned corpus to copy (set CORPUS_SOURCE)")
        shutil.copy(PINNED, self.corpus)

    def test_unit_turns_a_missing_corpus_into_a_skip_the_summary_says_so(self):
        rc, out, skip = self.run_unit_main("unit")
        self.assertEqual(rc, 0, out)
        self.assertIn("corpus fit and OpenCC tests SKIPPED", out)
        self.assertIn("CORPUS_OPTIONAL=[1]", (self.tmp / "build" / "tools-tests.log").read_text())
        self.assertIn("corpus fit and OpenCC tests SKIPPED", skip.read_text())

    def test_the_full_run_fails_on_a_missing_corpus(self):
        for what in ("all", "sim"):
            rc, out, skip = self.run_unit_main(what)
            self.assertEqual(rc, 1, out)
            self.assertIn("corpus check FAILED: corpus missing", out)
            self.assertFalse(skip.exists())
            self.assertIn("CORPUS_OPTIONAL=[]", (self.tmp / "build" / "tools-tests.log").read_text())

    def test_the_pinned_corpus_passes_every_mode_without_a_skip(self):
        self.pinned()
        for what in ("unit", "all"):
            rc, out, skip = self.run_unit_main(what)
            self.assertEqual(rc, 0, out)
            self.assertNotIn("SKIPPED", out)
            self.assertFalse(skip.exists())

    def test_a_stale_corpus_fails_every_mode(self):
        self.pinned()
        with open(self.corpus, "ab") as f:
            f.write("9999999\tcmn\t多出来的一句。\n".encode())
        for what in ("unit", "all"):
            rc, out, skip = self.run_unit_main(what)
            self.assertEqual(rc, 1, out)
            self.assertIn("corpus check FAILED: corpus stale", out)
            self.assertFalse(skip.exists())

    def without_opencc(self):
        py = self.tmp / "tools" / ".cache" / "py"
        shutil.rmtree(py, True)
        py.write_text("a file where pip must install: the install fails, offline")

    def test_unit_turns_an_opencc_that_cannot_be_installed_into_a_skip_named_as_opencc(self):
        self.pinned()
        self.without_opencc()
        rc, out, skip = self.run_unit_main("unit")
        self.assertEqual(rc, 0, out)
        self.assertIn("OpenCC tests SKIPPED, OpenCC unavailable: installing opencc==1.4.2 failed", out)
        self.assertIn("OpenCC unavailable", skip.read_text())
        self.assertIn("CORPUS_OPTIONAL=[1]", (self.tmp / "build" / "tools-tests.log").read_text())

    def test_unit_without_corpus_and_without_opencc_is_one_skip_line_and_the_full_run_fails(self):
        self.without_opencc()
        rc, out, skip = self.run_unit_main("unit")
        self.assertEqual(rc, 0, out)
        self.assertEqual(len(skip.read_text().splitlines()), 1)
        for what in ("all", "sim"):
            rc, out, skip = self.run_unit_main(what)
            self.assertEqual(rc, 1, out)
            self.assertIn("corpus check FAILED: OpenCC unavailable", out)
            self.assertFalse(skip.exists())

    def test_the_full_run_fails_on_an_opencc_that_cannot_be_installed(self):
        self.pinned()
        self.without_opencc()
        rc, out, _ = self.run_unit_main("all")
        self.assertEqual(rc, 1, out)
        self.assertIn("corpus check FAILED: OpenCC unavailable", out)

    def test_a_stale_corpus_fails_unit_even_when_opencc_is_missing_too(self):
        self.pinned()
        with open(self.corpus, "ab") as f:
            f.write("9999999\tcmn\t多出来的一句。\n".encode())
        self.without_opencc()
        rc, out, _ = self.run_unit_main("unit")
        self.assertEqual(rc, 1, out)
        self.assertIn("corpus check FAILED: corpus stale", out)


class NeedConverterTests(unittest.TestCase):
    """The converter tests are skipped (CORPUS_OPTIONAL) or error (full run) when OpenCC is absent."""

    def run_need(self, optional):
        env = {"CORPUS_OPTIONAL": "1"} if optional else {}
        with mock.patch.object(rime_corpus, "converter", side_effect=rime_corpus.ConverterUnavailable("OpenCC is not installed")), \
                mock.patch.dict(os.environ, env, clear=True):
            test_rime_corpus.need_converter()

    def test_absent_opencc(self):
        with self.assertRaises(unittest.SkipTest):
            self.run_need(True)
        with self.assertRaises(rime_corpus.ConverterUnavailable):
            self.run_need(False)


class FitTestsSetUpTests(unittest.TestCase):
    """FitTests errors on a missing corpus unless CORPUS_OPTIONAL is set; a stale corpus errors either way."""

    def set_up(self, corpus, optional):
        env = dict(os.environ)
        env.pop("CORPUS_OPTIONAL", None)
        if optional:
            env["CORPUS_OPTIONAL"] = "1"
        with mock.patch.object(rime_corpus, "CORPUS", corpus), mock.patch.dict(os.environ, env, clear=True):
            test_rime_corpus.FitTests.setUpClass()

    def test_missing(self):
        gone = Path(tempfile.gettempdir()) / "no-such-corpus.tsv"
        with self.assertRaises(unittest.SkipTest):
            self.set_up(gone, True)
        with self.assertRaises(rime_corpus.CorpusMissing):
            self.set_up(gone, False)

    def test_stale(self):
        with tempfile.NamedTemporaryFile() as f:
            f.write(b"x\n")
            f.flush()
            for optional in (True, False):
                with self.assertRaises(rime_corpus.CorpusUnavailable) as c:
                    self.set_up(Path(f.name), optional)
                self.assertNotIsInstance(c.exception, rime_corpus.CorpusMissing)


if __name__ == "__main__":
    unittest.main()
