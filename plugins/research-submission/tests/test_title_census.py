"""Tests of scripts/title_census.py (capability choose-title, #42). They run offline."""
import importlib.util
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

PLUGIN = Path(__file__).resolve().parent.parent
SCRIPT = PLUGIN / "scripts" / "title_census.py"
FIXTURE = PLUGIN / "tests" / "fixtures" / "crossref_titles_page.json"


def load():
    spec = importlib.util.spec_from_file_location("title_census", SCRIPT)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def run(*args: str) -> subprocess.CompletedProcess:
    return subprocess.run([sys.executable, str(SCRIPT), *args], capture_output=True, text=True)


class Exclusion(unittest.TestCase):
    # spec-example: choose-title / exclusion categories
    def test_exclusion_categories(self) -> None:
        tc = load()
        cases = {
            "Correction to: Spinal fusion outcomes": "correction",
            "Retraction Note: A cohort study": "retraction",
            'Letter to the editor concerning "Disc height after fusion"': "letter",
            'Answer to the letter to the editor of A. Author concerning "X"': "letter",
            "Announcements": "announcement",
            "In memoriam: a surgeon": "in-memoriam",
            "": "untitled",
            "Lumbar fusion versus decompression: a retrospective cohort study": None,
        }
        for title, expected in cases.items():
            with self.subTest(title=title):
                self.assertEqual(tc.exclusion_category(title), expected)


class Forms(unittest.TestCase):
    # spec-example: choose-title / forms of research titles
    def test_forms_of_research_titles(self) -> None:
        tc = load()
        cases = {
            "Lumbar fusion versus decompression: a retrospective cohort study": {"colon", "design-suffix", "versus"},
            "Early surgery is associated with a shorter hospital stay": {"declarative"},
            "Does age predict fusion?": {"question"},
            "Scoliosis: bracing is associated with less curve progression": {"colon", "declarative", "topic-colon"},
            "Sagittal alignment after fusion in older adults": set(),
        }
        for title, expected in cases.items():
            with self.subTest(title=title):
                self.assertEqual(set(tc.forms(title)), expected)


class Report(unittest.TestCase):
    # spec-example: choose-title / report from the fixture page
    def test_report_from_the_fixture_page(self) -> None:
        result = run("--from-file", str(FIXTURE), "--json")
        self.assertEqual(result.returncode, 0, result.stderr)
        report = json.loads(result.stdout)
        self.assertEqual(report["items"], 12)
        self.assertEqual(report["unique_dois"], 11)
        self.assertEqual(report["research"], 8)
        self.assertEqual(report["excluded"], {"correction": 1, "letter": 1, "announcement": 1})
        self.assertEqual(report["forms"]["colon"]["count"], 3)
        self.assertEqual(report["forms"]["colon"]["share"], 37.5)
        self.assertLessEqual(len(report["forms"]["colon"]["examples"]), 3)
        self.assertEqual(set(report["words"]), {"median", "q1", "q3"})

    # spec-example: choose-title / like filter
    def test_like_filter(self) -> None:
        result = run("--from-file", str(FIXTURE), "--json", "--like", "fusion")
        self.assertEqual(result.returncode, 0, result.stderr)
        like = json.loads(result.stdout)["like"]
        self.assertEqual(like["found"], 2)
        self.assertEqual(
            like["titles"],
            ["Cage subsidence after fusion: a multicenter analysis",
             "Lumbar fusion versus decompression: a retrospective cohort study"],
        )


class Fetch(unittest.TestCase):
    # spec-example: choose-title / cached pages are read without fetching
    def test_cached_pages_are_read_without_fetching(self) -> None:
        tc = load()
        page = json.loads(FIXTURE.read_text(encoding="utf-8"))
        with tempfile.TemporaryDirectory() as cache:
            folder = Path(cache) / "title-census" / "0000-0000"
            folder.mkdir(parents=True)
            (folder / "page-001.json").write_text(json.dumps(page), encoding="utf-8")

            def fail(url: str) -> dict:
                raise AssertionError(f"fetched {url}")

            items = tc.fetch_items("0000-0000", cache_root=Path(cache), refresh=False, max_pages=50, fetch=fail)
        self.assertEqual(len(items), 12)

    # spec-example: choose-title / malformed ISSN
    def test_malformed_issn(self) -> None:
        with tempfile.TemporaryDirectory() as cache:
            result = subprocess.run(
                [sys.executable, str(SCRIPT), "--issn", "12345"],
                capture_output=True, text=True, env={"RESEARCH_SUBMISSION_CACHE": cache, "PATH": "/usr/bin:/bin"},
            )
            self.assertEqual(result.returncode, 2)
            self.assertIn("ISSN", result.stderr)
            self.assertFalse(any(Path(cache).rglob("*.json")))


class Skill(unittest.TestCase):
    # spec-example: choose-title / stated rules of choose-title
    def test_stated_rules_of_choose_title(self) -> None:
        text = (PLUGIN / "skills" / "choose-title" / "SKILL.md").read_text(encoding="utf-8")
        self.assertRegex(text, r"(?m)^name: choose-title$")
        for word in ("title_census.py", "--like", "dry run", "exact", "English"):
            with self.subTest(word=word):
                self.assertIn(word, text)
        readme = (PLUGIN / "README.md").read_text(encoding="utf-8")
        self.assertRegex(readme, r"(?m)^\| `choose-title` \|")
        self.assertIn("title_census.py", readme)


if __name__ == "__main__":
    unittest.main()
