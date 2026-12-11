"""Tests of scripts/title_census.py (capability choose-title, #42). They run offline."""
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

PLUGIN = Path(__file__).resolve().parent.parent
REPO = PLUGIN.parent.parent
SCRIPT = PLUGIN / "scripts" / "title_census.py"
FIXTURE = PLUGIN / "tests" / "fixtures" / "crossref_titles_page.json"


def load():
    spec = importlib.util.spec_from_file_location("title_census", SCRIPT)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def run(*args: str, cache: str = None) -> subprocess.CompletedProcess:
    env = dict(os.environ)
    if cache is not None:
        env["RESEARCH_SUBMISSION_CACHE"] = cache
    return subprocess.run([sys.executable, str(SCRIPT), *args], capture_output=True, text=True, env=env)


def save_page(cache: str, issn: str, number: int, data: dict) -> Path:
    folder = Path(cache) / "title-census" / issn
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / f"page-{number:03d}.json"
    path.write_text(json.dumps(data), encoding="utf-8")
    return path


class Exclusion(unittest.TestCase):
    # spec-example: choose-title / exclusion categories
    def test_exclusion_categories(self) -> None:
        tc = load()
        cases = {
            "Correction to: Spinal fusion outcomes": "correction",
            "Publisher Correction: Spinal fusion outcomes": "correction",
            "Retraction Note: A cohort study": "retraction",
            "Notice of retraction: A cohort study": "retraction",
            'Letter to the editor concerning "Disc height after fusion"': "letter",
            'Answer to the letter to the editor of A. Author concerning "X"': "letter",
            "Authors’ reply": "letter",
            "Announcements": "announcement",
            "Issue Information": "announcement",
            "In memoriam: a surgeon": "in-memoriam",
            "": "untitled",
            "Lumbar fusion versus decompression: a retrospective cohort study": None,
            "Correction of adolescent idiopathic scoliosis with posterior instrumentation": None,
            "Letter fluency in older adults after spinal surgery": None,
            "Response to teriparatide in osteoporotic fractures": None,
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
            "Does age predict fusion? A cohort study": {"question"},
            "Scoliosis: bracing is associated with less curve progression": {"colon", "declarative", "topic-colon"},
            "Sagittal alignment after fusion in older adults": set(),
            "Lower back pain in adolescents": set(),
            "Increase in incidence of spinal infection": set(),
            "Do-not-resuscitate orders after spinal surgery": set(),
            "Age &lt;65 years versus &gt;65 years in fusion": {"versus"},
        }
        for title, expected in cases.items():
            with self.subTest(title=title):
                self.assertEqual(set(tc.forms(title)), expected)
        self.assertEqual(tc.clean("Age &lt;65 years versus &gt;65 years"), "Age <65 years versus >65 years")
        self.assertEqual(tc.clean("Age <65 years versus >65 years"), "Age <65 years versus >65 years")
        self.assertEqual(tc.clean("<i>In vivo</i> fusion"), "In vivo fusion")


class Report(unittest.TestCase):
    # spec-example: choose-title / report from the fixture page
    def test_report_from_the_fixture_page(self) -> None:
        result = run("--from-file", str(FIXTURE), "--json")
        self.assertEqual(result.returncode, 0, result.stderr)
        report = json.loads(result.stdout)
        self.assertEqual(report["items"], 12)
        self.assertEqual(report["distinct"], 11)
        self.assertEqual(report["unique_dois"], 11)
        self.assertEqual(report["research"], 8)
        self.assertEqual(report["excluded"], {"correction": 1, "letter": 1, "announcement": 1})
        self.assertIsNone(report["complete"])
        self.assertEqual(report["forms"]["colon"]["count"], 3)
        self.assertEqual(report["forms"]["colon"]["share"], 37.5)
        self.assertLessEqual(len(report["forms"]["colon"]["examples"]), 3)
        self.assertEqual(set(report["words"]), {"median", "q1", "q3"})

    # spec-example: choose-title / a malformed item
    def test_a_malformed_item(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            bad = Path(tmp) / "bad.json"
            bad.write_text(json.dumps({"message": {"items": ["not an object"]}}), encoding="utf-8")
            result = run("--from-file", str(bad))
        self.assertEqual(result.returncode, 1)
        self.assertIn("bad.json", result.stderr)
        self.assertNotIn("Traceback", result.stderr)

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


class SavedPages(unittest.TestCase):
    def test_no_network_module(self) -> None:
        text = SCRIPT.read_text(encoding="utf-8")
        for name in ("urllib.request", "urlopen", "http.client", "socket", "requests"):
            with self.subTest(name=name):
                self.assertNotIn(name, text)

    # spec-example: choose-title / a complete set of saved pages
    def test_a_complete_set_of_saved_pages(self) -> None:
        with tempfile.TemporaryDirectory() as cache:
            save_page(cache, "0000-0000", 1, json.loads(FIXTURE.read_text(encoding="utf-8")))
            result = run("--issn", "0000-0000", "--json", cache=cache)
        self.assertEqual(result.returncode, 0, result.stderr)
        report = json.loads(result.stdout)
        self.assertEqual(report["items"], 12)
        self.assertIs(report["complete"], True)

    # spec-example: choose-title / an incomplete set of saved pages
    def test_an_incomplete_set_of_saved_pages(self) -> None:
        items = [{"DOI": f"10.9999/p{n}", "title": [f"Title {n}"]} for n in range(1000)]
        with tempfile.TemporaryDirectory() as cache:
            save_page(cache, "0000-0000", 1, {"message": {"next-cursor": "AoE123", "items": items}})
            stop = run("--issn", "0000-0000", cache=cache)
            partial = run("--issn", "0000-0000", "--allow-incomplete", "--json", cache=cache)
            nxt = run("--issn", "0000-0000", "--next-url", cache=cache)
            pages = sorted(p.name for p in (Path(cache) / "title-census" / "0000-0000").iterdir())
        self.assertEqual(stop.returncode, 3)
        self.assertIn("cursor=AoE123", stop.stderr)
        self.assertEqual(partial.returncode, 0, partial.stderr)
        self.assertIs(json.loads(partial.stdout)["complete"], False)
        self.assertEqual(nxt.returncode, 0, nxt.stderr)
        answer = json.loads(nxt.stdout)
        self.assertIs(answer["complete"], False)
        self.assertEqual(answer["pages"], 1)
        self.assertIn("cursor=AoE123", answer["url"])
        self.assertNotIn("select", answer["url"])
        self.assertTrue(answer["save_as"].endswith("page-002.json"))
        self.assertEqual(pages, ["page-001.json"])

    # spec-example: choose-title / no saved page yet
    def test_no_saved_page_yet(self) -> None:
        with tempfile.TemporaryDirectory() as cache:
            result = run("--issn", "0000-0000", "--next-url", cache=cache)
        self.assertEqual(result.returncode, 0, result.stderr)
        answer = json.loads(result.stdout)
        self.assertIn("cursor=%2A", answer["url"])
        self.assertIn("rows=1000", answer["url"])
        self.assertTrue(answer["save_as"].endswith("page-001.json"))

    def test_a_gap_in_the_numbering_stops(self) -> None:
        page = json.loads(FIXTURE.read_text(encoding="utf-8"))
        with tempfile.TemporaryDirectory() as cache:
            save_page(cache, "0000-0000", 1, {"message": {"next-cursor": "AoE", "items": page["message"]["items"] * 100}})
            save_page(cache, "0000-0000", 3, page)
            result = run("--issn", "0000-0000", cache=cache)
        self.assertEqual(result.returncode, 3)
        self.assertIn("page-002.json", result.stderr)

    # spec-example: choose-title / malformed ISSN
    def test_malformed_issn(self) -> None:
        for issn in ("12345", "0006-3444\n"):
            with self.subTest(issn=issn), tempfile.TemporaryDirectory() as cache:
                result = run("--issn", issn, cache=cache)
                self.assertEqual(result.returncode, 2)
                self.assertIn("ISSN", result.stderr)
                self.assertFalse(any(Path(cache).rglob("*.json")))


class Store(unittest.TestCase):
    # spec-example: choose-title / an akashic query file
    def test_an_akashic_query_file(self) -> None:
        rows = [
            {"citekey": "a2025one", "title": "Lumbar fusion versus decompression: a cohort study", "year": 2025},
            {"citekey": "b2026two", "title": "Early surgery is associated with a shorter stay", "year": 2026},
            {"citekey": "c2026err", "title": "Erratum", "year": 2026},
        ]
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "query.json"
            path.write_text(json.dumps(rows), encoding="utf-8")
            result = run("--from-akashic", str(path), "--json")
        self.assertEqual(result.returncode, 0, result.stderr)
        report = json.loads(result.stdout)
        self.assertEqual(report["items"], 3)
        self.assertEqual(report["research"], 2)
        self.assertEqual(report["excluded"], {"correction": 1})
        self.assertIsNone(report["complete"])


class Entries(unittest.TestCase):
    # spec-example: choose-title / entries with a skip file
    def test_entries_with_a_skip_file(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            skip = Path(tmp) / "dry.txt"
            skip.write_text("⚠ x 的 DOI 10.9999/A1 已在：y\n", encoding="utf-8")
            out = Path(tmp) / "entries.json"
            result = run("--from-file", str(FIXTURE), "--entries", str(out), "--skip-dois", str(skip))
            entries = json.loads(out.read_text(encoding="utf-8")) if out.exists() else None
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len(entries), 10)
        by_doi = {e["doi"][0].lower(): e for e in entries}
        self.assertNotIn("10.9999/a1", by_doi)
        for entry in entries:
            self.assertEqual(entry["type"], "periodical-article")
            self.assertEqual(len(entry["doi"]), 1)
            self.assertEqual(entry["fields"]["journaltitle"], "Journal of Examples")
        self.assertEqual(by_doi["10.9999/a7"]["authors"], ["Example Study Group"])
        self.assertEqual(by_doi["10.9999/a8"]["fields"]["eid"], "e42")
        self.assertRegex(result.stderr, r"\b1\b.*already in the store")

    def test_entries_from_the_store_stop(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "query.json"
            path.write_text("[]", encoding="utf-8")
            result = run("--from-akashic", str(path), "--entries", str(Path(tmp) / "e.json"))
        self.assertEqual(result.returncode, 2)


class Skill(unittest.TestCase):
    # spec-example: choose-title / stated rules of choose-title
    def test_stated_rules_of_choose_title(self) -> None:
        text = (PLUGIN / "skills" / "choose-title" / "SKILL.md").read_text(encoding="utf-8")
        self.assertRegex(text, r"(?m)^name: choose-title$")
        for word in ("title_census.py", "--next-url", "--from-akashic", "--entries", "--skip-dois",
                     "safari-browser", "web-access.md", "--like", "dry run", "--tier exact", "--citekey",
                     "--limit 1", "--library", "English", "push"):
            with self.subTest(word=word):
                self.assertIn(word, text)
        self.assertNotIn("api.crossref.org", text)
        readme = (PLUGIN / "README.md").read_text(encoding="utf-8")
        self.assertRegex(readme, r"(?m)^\| `choose-title` \|")
        self.assertIn("title_census.py", readme)
        self.assertIn("choose-title", (REPO / "README.md").read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
