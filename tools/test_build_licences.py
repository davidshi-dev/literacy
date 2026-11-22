"""Tests for tools/build_licences.py (no network): python3 -m unittest discover -s tools -p 'test_*.py'"""
import hashlib
import io
import json
import tempfile
import unittest
import zipfile
from pathlib import Path

import build_licences


def archive() -> bytes:
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w") as bundle:
        bundle.writestr("third-party-notices/vcpkg/zeta.txt", "Zeta licence \xa9 2020".encode("latin-1"))
        bundle.writestr("third-party-notices/plugins/alpha.txt", "Alpha licence")
        bundle.writestr("third-party-notices/README.md", "not a licence text")
    return out.getvalue()


class LicenceTests(unittest.TestCase):
    def test_every_text_is_in_the_output_the_zip_in_path_order_and_a_latin1_text_is_kept(self):
        text = build_licences.assemble({"THIRD_PARTY_NOTICES.md": b"Notices", "LICENSE.txt": b"Wrapper",
                                        "third-party-notices.zip": archive(), "jieba-LICENSE": b"Jieba MIT",
                                        "hsk30-LICENSE": b"Hsk MIT", "cjk-decomp-README.md": b"Cjk notice",
                                        "apache-2.0-LICENSE.txt": b"Apache text", "unicode-LICENSE.txt": b"Unicode text"})
        for part in ["Notices", "Wrapper", "Alpha licence", "Zeta licence \xa9 2020", "Jieba MIT", "Hsk MIT", "Cjk notice", "Apache text", "Unicode text"]:
            self.assertIn(part, text)
        self.assertLess(text.index("Alpha licence"), text.index("Zeta licence"))
        self.assertNotIn("not a licence text", text)

    def test_an_input_that_does_not_match_its_pinned_hash_is_refused(self):
        folder = Path(tempfile.mkdtemp())
        (folder / "x").write_bytes(b"changed")
        entry = {"name": "x", "file": "x", "url": "unused", "sha256": hashlib.sha256(b"pinned").hexdigest()}
        with self.assertRaises(SystemExit) as stopped:
            build_licences.fetch(entry, folder)
        self.assertIn("does not match", str(stopped.exception))

    @unittest.skipUnless(all((build_licences.CACHE / e["file"]).exists()
                             for e in json.loads(build_licences.LOCK.read_text())["inputs"]),
                         "the pinned inputs are not cached (python3 tools/build_licences.py downloads them)")
    def test_the_shipped_file_is_what_the_lock_builds(self):
        files = {e["file"]: build_licences.fetch(e) for e in json.loads(build_licences.LOCK.read_text())["inputs"]}
        self.assertEqual(build_licences.OUT.read_text(encoding="utf-8"), build_licences.assemble(files))


if __name__ == "__main__":
    unittest.main()
