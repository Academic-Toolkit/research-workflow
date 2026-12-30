"""Tests of scripts/title_census.py (capability choose-title, #42). They run offline."""
import importlib.util
import json
import os
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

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


def works(first: int, last: int, issn: str = "0000-0000") -> list:
    return [{"DOI": f"10.9999/p{n}", "ISSN": [issn], "title": [f"Title {n}"]} for n in range(first, last)]


def response(items: list, total: int, cursor: str = "AoE123") -> dict:
    return {"status": "ok", "message": {"next-cursor": cursor, "total-results": total, "items": items}}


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
            "Statins reduce mortality after hip fracture": {"declarative"},
            "Early mobilisation does not reduce pain": {"declarative"},
            "Weight loss may prevent knee pain": {"declarative"},
            "Delayed surgery results in a longer hospital stay": {"declarative"},
            "Patients who are frail are at higher risk of falls": {"declarative"},
            "Strategies to prevent surgical site infection": set(),
            "Utilizing machine learning to accurately predict length of stay": set(),
            "Effect of a drug that reduces bleeding": set(),
            "The relationship between what is measured and pain": set(),
            "Impact of early walking on outcomes following lower limb surgery": set(),
            "Predictive value of grip strength for falls following a decrease in weight": set(),
            "Translation, adaptation and validation of a lower back pain scale": set(),
            "Clinical outcomes of braces versus casts in fractures presenting as lower leg pain": {"versus"},
            "Long-term results in children with hip dysplasia": set(),
            "Recent increases in the cost of implants": set(),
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

    # spec-example: choose-title / a full last page that completes the journal
    def test_a_full_last_page_that_completes_the_journal(self) -> None:
        with tempfile.TemporaryDirectory() as cache:
            save_page(cache, "0000-0000", 1, response(works(0, 1000), 1000))
            nxt = run("--issn", "0000-0000", "--next-url", cache=cache)
        self.assertEqual(json.loads(nxt.stdout),
                         {"complete": True, "pages": 1, "total_results": 1000, "url": None, "save_as": None})

    # spec-example: choose-title / saved pages that are not the whole journal
    def test_saved_pages_that_are_not_the_whole_journal(self) -> None:
        entry = {"type": "periodical-article", "title": "Title 0", "doi": ["10.9999/p0"]}
        cases = [
            ("an empty list", [[]], 1, ["page-001.json"], None),
            ("a file written by --entries", [[entry]], 1, ["page-001.json"], None),
            ("no total-results", [{"message": {"items": works(0, 1)}}], 1, ["total-results"], None),
            ("an error body", [{"status": "failed", "message": [{"type": "x"}]}], 1, ["page-001.json"], None),
            ("no works for the ISSN", [response([], 0)], 1, ["no works"], None),
            ("a short page before the last", [response(works(0, 1), 9999), response(works(1, 2), 9999)], 1,
             ["page-001.json: 1 items"], "page"),
            ("another journal", [response(works(0, 20, "1111-1111"), 5000)], 1, ["ISSN 0000-0000"], None),
            ("a short first page", [response(works(0, 970), 4236)], 3,
             ["970 of the 4236", "page-001.json has 970 of its 1000"], "page"),
            ("a short last page", [response(works(0, 1000), 1236), response(works(1000, 1229), 1236)], 3,
             ["1229 of the 1236", "page-002.json has 229 of its 236"], "page"),
            ("page 1 saved again as page 2",
             [response(works(0, 1000), 2500), response(works(0, 1000), 2500), response(works(2000, 2500), 2500)], 3,
             ["1500 of the 2500"], "folder"),
            ("an empty second page", [response(works(0, 1000), 2500), response([], 2500)], 3,
             ["1000 of the 2500", "page-002.json has 0 of its 1000"], "page"),
            ("an empty second page that names no works", [response(works(0, 1000), 2500), response([], 0)], 3,
             ["1000 of the 2500", "page-002.json has 0 of its 1000"], "page"),
        ]
        for label, pages, status, messages, again in cases:
            with self.subTest(pages=label), tempfile.TemporaryDirectory() as cache:
                for number, page in enumerate(pages, 1):
                    save_page(cache, "0000-0000", number, page)
                for option in ("--json", "--next-url"):
                    result = run("--issn", "0000-0000", option, cache=cache)
                    self.assertEqual(result.returncode, status, option + result.stdout[:300] + result.stderr)
                    self.assertEqual(result.stdout, "")
                    for message in messages:
                        self.assertIn(message, result.stderr)
                    self.assertEqual("move only this file away" in result.stderr, again == "page", result.stderr)
                    self.assertEqual("start from the first page" in result.stderr, again is not None, result.stderr)
                    self.assertNotIn("Traceback", result.stderr)
                partial = run("--issn", "0000-0000", "--allow-incomplete", "--json", cache=cache)
                if status == 3:
                    self.assertIs(json.loads(partial.stdout)["complete"], False)
                else:
                    self.assertEqual(partial.returncode, 1)

    # spec-example: choose-title / a short page fetched again
    def test_a_short_page_fetched_again(self) -> None:
        full = [response(works(0, 1000), 2236, "AoE1"), response(works(1000, 2000), 2236, "AoE2"),
                response(works(2000, 2236), 2236, "AoE3")]
        short = response(works(1000, 1970), 2236, "AoE2")
        for label, saved, status, after in (("the last page saved", [full[0], short], 3, "page-003.json"),
                                            ("a page before the last", [full[0], short, full[2]], 1, None)):
            with self.subTest(short=label), tempfile.TemporaryDirectory() as cache:
                for number, page in enumerate(saved, 1):
                    save_page(cache, "0000-0000", number, page)
                stop = run("--issn", "0000-0000", "--next-url", cache=cache)
                self.assertEqual(stop.returncode, status, stop.stderr)
                self.assertIn("page-002.json", stop.stderr)
                self.assertIn("move only this file away", stop.stderr)
                (Path(cache) / "title-census" / "0000-0000" / "page-002.json").rename(Path(cache) / "short.json")
                again = json.loads(run("--issn", "0000-0000", "--next-url", cache=cache).stdout)
                self.assertRegex(again["url"], r"cursor=AoE1$")
                self.assertTrue(again["save_as"].endswith("page-002.json"))
                save_page(cache, "0000-0000", 2, full[1])
                if after:
                    answer = json.loads(run("--issn", "0000-0000", "--next-url", cache=cache).stdout)
                    self.assertRegex(answer["url"], r"cursor=AoE2$")
                    self.assertTrue(answer["save_as"].endswith(after))
                    save_page(cache, "0000-0000", 3, full[2])
                report = json.loads(run("--issn", "0000-0000", "--json", cache=cache).stdout)
                self.assertEqual(report["unique_dois"], 2236)
                self.assertIs(report["complete"], True)

    # spec-example: choose-title / a page saved twice
    def test_a_page_saved_twice(self) -> None:
        with tempfile.TemporaryDirectory() as cache:
            for number in (1, 2):
                save_page(cache, "0000-0000", number, response(works(0, 1000), 2500))
            answer = json.loads(run("--issn", "0000-0000", "--next-url", cache=cache).stdout)
        self.assertIs(answer["complete"], False)
        self.assertEqual(answer["total_results"], 2500)
        self.assertIn("cursor=AoE123", answer["url"])
        self.assertTrue(answer["save_as"].endswith("page-003.json"))

    # spec-example: choose-title / an incomplete set of saved pages
    def test_an_incomplete_set_of_saved_pages(self) -> None:
        with tempfile.TemporaryDirectory() as cache:
            save_page(cache, "0000-0000", 1, response(works(0, 1000), 1500))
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
        self.assertEqual(answer["total_results"], 1500)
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

    # spec-example: choose-title / a gap in the numbering
    def test_a_gap_in_the_numbering_stops(self) -> None:
        with tempfile.TemporaryDirectory() as cache:
            save_page(cache, "0000-0000", 1, response(works(0, 1000), 2012, cursor="AoE1"))
            save_page(cache, "0000-0000", 3, response(works(2000, 2012), 2012, cursor="AoE3"))
            result = run("--issn", "0000-0000", cache=cache)
            nxt = run("--issn", "0000-0000", "--next-url", cache=cache)
            partial = run("--issn", "0000-0000", "--allow-incomplete", "--json", cache=cache)
        self.assertEqual(result.returncode, 3)
        self.assertIn("page-002.json", result.stderr)
        self.assertRegex(result.stderr, r"cursor=AoE1\b")
        answer = json.loads(nxt.stdout)
        self.assertRegex(answer["url"], r"cursor=AoE1$")
        self.assertTrue(answer["save_as"].endswith("page-002.json"))
        self.assertEqual(answer["missing"], ["page-002.json"])
        report = json.loads(partial.stdout)
        self.assertEqual(report["items"], 1012)
        self.assertIs(report["complete"], False)

    def test_an_unreadable_folder_of_saved_pages_stops(self) -> None:
        tc = load()
        with tempfile.TemporaryDirectory() as cache:
            save_page(cache, "0000-0000", 1, response(works(0, 1), 1))
            with mock.patch.object(Path, "iterdir", side_effect=PermissionError(13, "Permission denied")):
                with self.assertRaises(tc.CensusError) as stop:
                    tc.saved_pages("0000-0000", Path(cache))
        self.assertEqual(stop.exception.status, 1)
        self.assertIn("0000-0000", str(stop.exception))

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
            text = run("--from-akashic", str(path))
        self.assertEqual(result.returncode, 0, result.stderr)
        report = json.loads(result.stdout)
        self.assertEqual(report["items"], 3)
        self.assertEqual(report["research"], 2)
        self.assertEqual(report["excluded"], {"correction": 1})
        self.assertIsNone(report["complete"])
        self.assertIn("complete: unknown", text.stdout)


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

    # spec-example: choose-title / a skipped DOI that ends in a closing bracket
    def test_a_skipped_doi_that_ends_in_a_closing_bracket(self) -> None:
        dois = ["10.1061/(ASCE)0733-9399(2003)129:1(1)", "10.1000/b2", "10.1000/c3", "10.1000/d4"]
        items = [{"DOI": doi.lower(), "title": [f"Title {n}"], "published": {"date-parts": [[2003]]},
                  "container-title": ["Journal of Examples"]} for n, doi in enumerate(dois)]
        with tempfile.TemporaryDirectory() as tmp:
            page, skip, out = Path(tmp) / "page.json", Path(tmp) / "dry.txt", Path(tmp) / "entries.json"
            page.write_text(json.dumps(items), encoding="utf-8")
            skip.write_text(f"⚠ x 的 DOI {dois[0]} 已在：y\n(see {dois[1]}).\n[\"{dois[2]}\",\n", encoding="utf-8")
            result = run("--from-file", str(page), "--entries", str(out), "--skip-dois", str(skip))
            entries = json.loads(out.read_text(encoding="utf-8"))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual([e["doi"] for e in entries], [["10.1000/d4"]])
        self.assertRegex(result.stderr, r"\b3\b.*already in the store")

    # spec-example: choose-title / entries into the folder of the saved pages
    def test_entries_into_the_folder_of_the_saved_pages(self) -> None:
        with tempfile.TemporaryDirectory() as cache, tempfile.TemporaryDirectory() as other:
            page = save_page(cache, "0000-0000", 1, json.loads(FIXTURE.read_text(encoding="utf-8")))
            before = page.read_bytes()
            link = Path(other) / "link"
            link.symlink_to(page.parent, target_is_directory=True)
            unsaved = Path(other) / "unsaved.json"
            unsaved.symlink_to("link/page-002.json")
            for out in (page, page.parent / "all.json", link / "page-001.json", unsaved,
                        link / ".." / "0000-0000" / "page-001.json"):
                for source in (["--issn", "0000-0000"], ["--from-file", str(FIXTURE)]):
                    with self.subTest(out=out.name, source=source[0]):
                        result = run(*source, "--entries", str(out), cache=cache)
                        self.assertEqual(result.returncode, 2, result.stderr)
                        self.assertIn("--entries", result.stderr)
                        self.assertEqual(page.read_bytes(), before)
            self.assertEqual([p.name for p in page.parent.iterdir()], ["page-001.json"])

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
                     "--limit 1", "--library", "English", "push", "total_results", "95%", "mktemp -d",
                     "resolve-venues", "只移開那一頁"):
            with self.subTest(word=word):
                self.assertIn(word, text)
        self.assertNotIn("api.crossref.org", text)
        commands = [line for block in re.findall(r"(?ms)^ *```bash\n(.*?)^ *```", text) for line in block.splitlines()]
        for line in commands:
            if line.split()[:1] == ["akashic"]:
                with self.subTest(command=line.strip()):
                    self.assertIn("--library", line)
        for name in ("store-titles.json", "census.json", "all.json", "new.json", "dry-run.txt"):
            with self.subTest(file=name):
                self.assertEqual(re.findall(rf"(?<!<work>/)\b{re.escape(name)}", "\n".join(commands)), [])
        readme = (PLUGIN / "README.md").read_text(encoding="utf-8")
        self.assertRegex(readme, r"(?m)^\| `choose-title` \|")
        self.assertIn("title_census.py", readme)
        self.assertIn("choose-title", (REPO / "README.md").read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
