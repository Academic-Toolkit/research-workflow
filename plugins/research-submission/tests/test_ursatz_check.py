"""Tests for the Ursatz files and their checker (capability venue-ursatz).

Each test carries a `spec-example:` marker naming the Example it checks.
Every DOI, heading and venue in this file is invented.
"""
import contextlib
import io
import tempfile
import unittest
from pathlib import Path

from ursatz_support import PLUGIN, VENUE_ID, load_script, make_root


def run_main(module, argv):
    """Call module.main(argv) and return (exit status, printed text)."""
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        status = module.main(argv)
    return status, out.getvalue()


class Enumeration(unittest.TestCase):
    """Requirement: Tools that read venue records skip Ursatz files."""

    def setUp(self):
        self.files = load_script("venue_files")

    def _root_with_ursatz(self, tmp):
        venue_dir = make_root(tmp)
        (venue_dir / "journal-of-examples.ursatz.yaml").write_text("schema_version: 1\n", encoding="utf-8")
        readings = venue_dir / "journal-of-examples.ursatz"
        readings.mkdir()
        (readings / "10.1234_example.2025.001.yaml").write_text("doi: 10.1234/example.2025.001\n", encoding="utf-8")
        return venue_dir

    def test_which_paths_are_ursatz_files(self):
        # spec-example: venue-ursatz / which paths are Ursatz files
        rows = [
            ("test/journal-of-examples.yaml", False),
            ("test/journal-of-examples.ursatz.yaml", True),
            ("test/journal-of-examples.ursatz/10.1234_example.2025.001.yaml", True),
            ("test/journal-of-examples.ursatz/10.1234_example.2025.001.second.yaml", True),
            ("test/ursatz.yaml", False),
            ("test/journal-of-ursatz.yaml", False),
        ]
        for path, expected in rows:
            with self.subTest(path=path):
                self.assertEqual(self.files.is_ursatz_file(Path("venues") / path), expected)

    def test_enumeration_leaves_ursatz_files_out(self):
        # spec-example: venue-ursatz / which paths are Ursatz files
        with tempfile.TemporaryDirectory() as tmp:
            venue_dir = self._root_with_ursatz(tmp)
            found = self.files.venue_record_files(Path(tmp))
            self.assertEqual(found, [venue_dir / "journal-of-examples.yaml"])

    def test_validator_without_arguments_validates_the_record_only(self):
        # spec-example: venue-ursatz / which paths are Ursatz files
        validate = load_script("validate")
        with tempfile.TemporaryDirectory() as tmp:
            self._root_with_ursatz(tmp)
            validate.ROOT = Path(tmp)
            status, text = run_main(validate, ["validate.py"])
        self.assertEqual(status, 0)
        self.assertIn("journal-of-examples.yaml", text)
        self.assertNotIn("ursatz", text)
        self.assertIn("1 個檔案", text)

    def test_validator_given_an_ursatz_file_names_it_and_does_not_fail(self):
        # spec-example: venue-ursatz / which paths are Ursatz files
        validate = load_script("validate")
        with tempfile.TemporaryDirectory() as tmp:
            venue_dir = self._root_with_ursatz(tmp)
            validate.ROOT = Path(tmp)
            sample_list = venue_dir / "journal-of-examples.ursatz.yaml"
            status, text = run_main(validate, ["validate.py", str(sample_list)])
            self.assertEqual(status, 0)
            lines = [line for line in text.splitlines() if "journal-of-examples.ursatz.yaml" in line]
            self.assertEqual(len(lines), 1)
            self.assertIn("Ursatz", lines[0])
            self.assertNotIn("[schema]", text)
            status, text = run_main(validate, ["validate.py", str(venue_dir / "journal-of-examples.yaml"),
                                               str(sample_list)])
            self.assertEqual(status, 0)
            self.assertIn("1 個檔案", text)

    def test_freshness_script_enumerates_records_only(self):
        # spec-example: venue-ursatz / which paths are Ursatz files
        verify = load_script("verify")
        with tempfile.TemporaryDirectory() as tmp:
            self._root_with_ursatz(tmp)
            verify.ROOT = Path(tmp)
            verify.check_source = lambda src: ("UNCHANGED", "stubbed", None)
            status, text = run_main(verify, ["verify.py"])
        self.assertEqual(status, 0)
        self.assertEqual([line for line in text.splitlines() if line and not line.startswith(" ")], [VENUE_ID])

    def test_bundled_corpus_enumeration_matches_plain_records(self):
        # spec-example: venue-ursatz / which paths are Ursatz files
        found = self.files.venue_record_files(PLUGIN)
        self.assertTrue(found)
        self.assertTrue(all(not self.files.is_ursatz_file(p) for p in found))


if __name__ == "__main__":
    unittest.main()
