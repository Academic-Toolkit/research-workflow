"""Tests for the Ursatz files and their checker (capability venue-ursatz).

Each test carries a `spec-example:` marker naming the Example it checks.
Every DOI, heading and venue in this file is invented.
"""
import contextlib
import io
import tempfile
import unittest
from pathlib import Path

import yaml

from ursatz_support import (DOCUMENT_PROSE, PLAIN_PROSE, PLUGIN, VENUE_ID, build_complete_venue, invented_reading,
                            load_script, make_root, write_document)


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
            validate = load_script("validate")
            validate.ROOT = Path(tmp)
            self.assertEqual(validate.record_files(), [str(venue_dir / "journal-of-examples.yaml")])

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

    def test_what_each_tool_enumerates(self):
        # spec-example: venue-ursatz / what each tool enumerates
        # The validator keeps its glob (no hidden files, symlinked directories followed); the freshness
        # script keeps its rglob. Only Ursatz files are taken out of either.
        import os
        validate, verify = load_script("validate"), load_script("verify")
        with tempfile.TemporaryDirectory() as tmp, tempfile.TemporaryDirectory() as elsewhere:
            venue_dir = self._root_with_ursatz(tmp)
            (venue_dir / ".hidden.yaml").write_text("id: test/hidden\n", encoding="utf-8")
            (Path(elsewhere) / "linked.yaml").write_text("id: linked/record\n", encoding="utf-8")
            os.symlink(elsewhere, Path(tmp) / "venues" / "link")
            validate.ROOT = verify.ROOT = Path(tmp)
            listed = [str(Path(f).relative_to(Path(tmp) / "venues")) for f in validate.record_files()]
            self.assertEqual(listed, ["link/linked.yaml", "test/journal-of-examples.yaml"])
            listed = [str(f.relative_to(Path(tmp) / "venues")) for f in verify.record_files()]
            self.assertEqual(listed, ["test/.hidden.yaml", "test/journal-of-examples.yaml"])

    def test_an_argument_is_judged_by_its_path_under_venues(self):
        # spec-example: venue-ursatz / arguments given to the record validator
        rows = [
            ("checkout.ursatz/plugin/venues/test/journal-of-examples.yaml", False),
            ("plugin/venues/test/journal-of-examples.ursatz.yaml", True),
            ("plugin/venues/test/journal-of-examples.ursatz/10.1234_example.2025.001.yaml", True),
            ("work.ursatz/rec.yaml", False),
            ("anywhere/rec.ursatz.yaml", True),
        ]
        for path, expected in rows:
            with self.subTest(path=path):
                self.assertEqual(self.files.is_ursatz_argument(path), expected)
        validate = load_script("validate")
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "work.ursatz" / "plugin"
            venue_dir = make_root(root)
            validate.ROOT = root
            status, text = run_main(validate, ["validate.py", str(venue_dir / "journal-of-examples.yaml")])
            self.assertEqual(status, 0)
            self.assertIn("1 個檔案", text)
            self.assertNotIn("Ursatz", text)

    def test_bundled_corpus_enumeration_matches_plain_records(self):
        # spec-example: venue-ursatz / which paths are Ursatz files
        validate = load_script("validate")
        validate.ROOT = PLUGIN
        found = validate.record_files()
        self.assertTrue(found)
        self.assertTrue(all(not self.files.is_ursatz_file(Path(p).relative_to(PLUGIN / "venues")) for p in found))



core = load_script("ursatz_core")
check = load_script("ursatz_check")


class Venue:
    """A complete Ursatz of the test venue in a temporary root, with helpers to break one thing."""

    def __init__(self, document=True):
        self._tmp = tempfile.TemporaryDirectory()
        self.root = Path(self._tmp.name)
        self.paths, self.names = build_complete_venue(self.root, document=document)

    def __enter__(self):
        return self

    def __exit__(self, *_exc):
        self._tmp.cleanup()

    def listed(self):
        return core.load_yaml(self.paths.sample_list)

    def change_list(self, change):
        listed = self.listed()
        change(listed)
        core.write_yaml(self.paths.sample_list, listed)

    def reading_path(self, name, second=False):
        return self.paths.readings / f"{core.key_of(self.names[name])}{'.second' if second else ''}.yaml"

    def change_reading(self, name, change, second=False):
        path = self.reading_path(name, second)
        reading = core.load_yaml(path)
        change(reading)
        core.write_yaml(path, reading)

    def article(self, listed, name):
        return next(a for a in listed["articles"] if a["doi"] == self.names[name])

    def problems(self, complete=False):
        return check.problems(self.root, VENUE_ID, complete=complete)

    def assert_reported(self, case, *phrases, complete=False):
        found = self.problems(complete=complete)
        for phrase in phrases:
            case.assertTrue(any(phrase in line for line in found), f"{phrase!r} not in {found}")


class Files(unittest.TestCase):
    """Requirement: An Ursatz is kept in three kinds of file beside the venue record."""

    def test_article_keys(self):
        # spec-example: venue-ursatz / article keys
        rows = [("10.1234/example.2025.001", "10.1234_example.2025.001"),
                ("10.1234/EX(25)7", "10.1234_ex_25_7")]
        for doi, key in rows:
            with self.subTest(doi=doi):
                self.assertEqual(core.key_of(doi), key)

    def test_the_files_of_a_venue_are_located_from_its_id(self):
        paths = core.paths(Path("/root"), VENUE_ID)
        self.assertEqual(str(paths.sample_list), "/root/venues/test/journal-of-examples.ursatz.yaml")
        self.assertEqual(str(paths.document), "/root/venues/test/journal-of-examples.ursatz.md")
        self.assertEqual(str(paths.frame), "/root/venues/test/journal-of-examples.ursatz/frame.tsv")

    def test_the_complete_test_venue_has_no_problem(self):
        with Venue() as venue:
            self.assertEqual(venue.problems(complete=True), [])

    def test_a_file_in_the_readings_directory_that_belongs_to_no_article(self):
        with Venue() as venue:
            (venue.paths.readings / "10.1234_example.2099.999.yaml").write_text("doi: x\n", encoding="utf-8")
            venue.assert_reported(self, "10.1234_example.2099.999.yaml")

    def test_a_full_text_in_the_readings_directory_is_reported(self):
        with Venue() as venue:
            (venue.paths.readings / "example.2025.001.pdf").write_bytes(b"%PDF invented")
            venue.assert_reported(self, "example.2025.001.pdf", "no full text")
            status, _text = run_main(check, ["ursatz_check.py", "check", "--complete", VENUE_ID,
                                             "--root", str(venue.root)])
            self.assertEqual(status, 1)

    def test_two_articles_with_one_key(self):
        self.assertEqual(core.key_of("10.1234/a(b"), core.key_of("10.1234/a)b"))
        with Venue() as venue:
            def change(listed):
                listed["articles"].append({"doi": venue.names["r1"].replace("/", "(", 1), "type": "regular",
                                           "status": "pending"})
            venue.change_list(change)
            venue.assert_reported(self, "have the same key")

    def test_a_document_line_with_a_local_path(self):
        with Venue() as venue:
            write_document(venue.root, DOCUMENT_PROSE.replace("One short paper was not obtained.",
                                                              "The files are in /Users/someone/texts."))
            venue.assert_reported(self, "the line holds a local path")

    def test_the_block_reports_abstracts_with_labelled_parts(self):
        render = load_script("ursatz_render")
        with Venue() as venue:
            venue.change_reading("r1", lambda reading: reading["quantities"].update(abstract_structured=True))
            text = render.render(venue.root, VENUE_ID)
            self.assertIn("| regular | 5 | 1 |", text)
            self.assertIn("| short | 2 | 0 |", text)


class SampleList(unittest.TestCase):
    """Requirement: The sample list records how the sample was drawn."""

    def test_problems_in_a_sample_list(self):
        # spec-example: venue-ursatz / problems in a sample list
        def status_done(listed, venue):
            venue.article(listed, "r1")["status"] = "done"

        def threshold_half(listed, _venue):
            listed["threshold"] = 0.5

        def window_a_day_late(listed, _venue):
            listed["window"]["until"] = "2026-12-16"

        def a_doi_twice(listed, venue):
            listed["articles"].append(dict(venue.article(listed, "r1")))

        def a_doi_outside_the_frame(listed, _venue):
            listed["articles"].append({"doi": "10.1234/example.2099.999", "type": "regular", "status": "pending"})

        def ineligible_without_note(listed, venue):
            article = venue.article(listed, "s3")
            article["status"] = "ineligible"

        def quota_zero(listed, _venue):
            listed["quotas"]["regular"] = 0

        rows = [
            (None, None),
            (status_done, "the status is not one of"),
            (threshold_half, "the threshold is not greater than 0.5"),
            (window_a_day_late, "the window does not end on the sampling date"),
            (a_doi_twice, "appears twice"),
            (a_doi_outside_the_frame, "is not in the frame"),
            (ineligible_without_note, "the note is missing"),
            (quota_zero, "the quota is not a positive integer or `all`"),
        ]
        for change, phrase in rows:
            with self.subTest(case=getattr(change, "__name__", "well formed")), Venue() as venue:
                if change is None:
                    self.assertEqual(venue.problems(), [])
                else:
                    venue.change_list(lambda listed: change(listed, venue))
                    venue.assert_reported(self, phrase)

    def test_an_article_marked_read_without_a_reading(self):
        with Venue() as venue:
            venue.reading_path("r1").unlink()
            venue.assert_reported(self, venue.names["r1"], "no first reading")

    def test_a_reading_of_an_article_that_is_not_marked_read(self):
        with Venue() as venue:
            venue.change_list(lambda listed: venue.article(listed, "r1").update(status="pending"))
            venue.assert_reported(self, venue.names["r1"], "whose status is pending")

    def test_a_venue_record_that_cannot_be_read_is_a_problem_line(self):
        with Venue() as venue:
            venue.paths.record.write_text("identity: [unclosed\n", encoding="utf-8")
            status, text = run_main(check, ["ursatz_check.py", "check", VENUE_ID, "--root", str(venue.root)])
            self.assertEqual(status, 1)
            self.assertIn("venue record", text)

    def test_the_venue_is_the_one_of_the_record_beside_it(self):
        with Venue() as venue:
            venue.change_list(lambda listed: listed.update(venue="test/another-journal"))
            venue.assert_reported(self, "is not the venue id")


class Scheme(unittest.TestCase):
    """Requirement: Labels come from the scheme of the sample list."""

    def test_scheme_problems(self):
        # spec-example: venue-ursatz / scheme problems
        def without_transition(listed, _v):
            listed["scheme"]["roles"]["values"].remove("transition")

        def another_order(listed, _v):
            listed["scheme"]["roles"]["values"].reverse()

        def no_other(listed, _v):
            listed["scheme"]["idea_functions"].remove("other")

        def not_a_label(listed, _v):
            listed["scheme"]["section_kinds"] = ["introduction", "Introduction", "other"]

        rows = [
            (None, None),
            (without_transition, "the roles differ from the default scheme"),
            (another_order, "the roles differ from the default scheme"),
            (no_other, "idea_functions: `other` is missing"),
            (not_a_label, "`Introduction` is not a label"),
        ]
        for change, phrase in rows:
            with self.subTest(case=getattr(change, "__name__", "default roles")), Venue() as venue:
                if change is None:
                    self.assertEqual(venue.problems(), [])
                else:
                    venue.change_list(lambda listed: change(listed, venue))
                    venue.assert_reported(self, phrase)
        with self.subTest(case="an idea labelled other without a note"), Venue() as venue:
            venue.change_reading("r1", lambda reading: reading["ideas"][0].update(function="other"))
            venue.assert_reported(self, "labelled `other` and the note is missing")
        with self.subTest(case="a section labelled other with a note"), Venue() as venue:
            venue.change_reading("s1", lambda reading: reading["sections"][1].update(
                kind="other", note="Simulation and real data under one heading."))
            self.assertEqual([p for p in venue.problems() if "other" in p], [])

    def test_a_reading_that_uses_a_label_the_scheme_does_not_have(self):
        with Venue() as venue:
            venue.change_reading("r1", lambda reading: reading["sections"][3].update(kind="numerical"))
            venue.assert_reported(self, "section 4", "`numerical` is not a section kind")
        with Venue() as venue:
            venue.change_reading("r1", lambda reading: reading["ideas"][0].update(roles=["context", "aside"]))
            venue.assert_reported(self, "`aside` is not a role")

    def test_a_reading_made_under_an_earlier_scheme_version(self):
        with Venue() as venue:
            venue.change_list(lambda listed: listed["scheme"].update(version=2))
            venue.assert_reported(self, "made under another scheme version")

    def test_the_default_scheme_carries_the_nine_roles_of_flow(self):
        default = yaml.safe_load((PLUGIN / "schema" / "ursatz-scheme.yaml").read_text(encoding="utf-8"))
        self.assertEqual(default["roles"]["values"], ["question", "context", "definition", "claim", "support",
                                                      "example", "contrast", "scope", "transition"])
        self.assertEqual(default["roles"]["source"], {"plugin": "flow", "version": "0.1.3"})
        for name in ("section_kinds", "idea_functions"):
            self.assertIn("other", default[name])


class NoArticleText(unittest.TestCase):
    """Requirement: No Ursatz file holds article text or a local path."""

    def test_values_that_are_reported(self):
        # spec-example: venue-ursatz / values that are reported
        rows = [
            ("reading", lambda r: r["sections"][0].update(heading="H" * 121), "longer than 120 characters"),
            ("list", lambda l: l["articles"][0].update(note="n" * 201), "longer than 200 characters"),
            ("list", lambda l: l["articles"][0].update(note="/Users/someone/texts"), "the value is a local path"),
            ("list", lambda l: l["type_assignment"].update(source="~/Downloads/listing"), "the value is a local path"),
            ("list", lambda l: l["type_assignment"].update(source="https://example.org/issues"), None),
            ("reading", lambda r: r.update(fulltext_path="texts/a.pdf"), "the key fulltext_path is not allowed"),
            ("reading", lambda r: r["ideas"][0].update(quote="a sentence"), "the key quote is not allowed"),
            ("reading", lambda r: r["sections"][0].update(note="C:\\texts\\a.pdf"), "the value is a local path"),
            ("list", lambda l: l["articles"][0].update(note="downloaded to /Users/someone/Downloads/x.pdf"),
             "the value is a local path"),
            ("list", lambda l: l["articles"][0].update(note="see file:///tmp/x.pdf"), "the value is a local path"),
            ("list", lambda l: l["articles"][0].update(note="kept on C:/texts"), "the value is a local path"),
            ("list", lambda l: l["articles"][0].update(note="the ratio and/or the count"), None),
        ]
        for target, change, phrase in rows:
            with self.subTest(phrase=phrase, target=target), Venue() as venue:
                if target == "list":
                    venue.change_list(change)
                else:
                    venue.change_reading("r1", change)
                if phrase is None:
                    self.assertEqual(venue.problems(), [])
                else:
                    venue.assert_reported(self, phrase)


class Readings(unittest.TestCase):
    """Requirement: A reading records the sections and ideas of one article."""

    def test_coverage_of_the_paragraphs_of_a_section(self):
        # spec-example: venue-ursatz / coverage of the paragraphs of a section
        readings = load_script("ursatz_readings")
        rows = [
            (5, [(1, 2), (3, 3), (4, 5)], []),
            (5, [(1, 2), (4, 5)], ["paragraph 3 is not covered"]),
            (5, [(1, 3), (3, 5)], ["paragraph 3 is covered twice"]),
            (5, [(1, 2), (3, 6)], ["paragraph 6 is outside the section"]),
            (5, [(3, 5), (1, 2)], ["the ideas are out of order"]),
            (0, [], []),
            (0, [(1, 1)], ["paragraph 1 is outside the section"]),
        ]
        for paragraphs, pairs, expected in rows:
            with self.subTest(paragraphs=paragraphs, pairs=pairs):
                self.assertEqual(readings.coverage_problems(paragraphs, pairs), expected)

    def test_ideas_that_leave_a_paragraph_out(self):
        with Venue() as venue:
            def leave_out(reading):
                reading["sections"][0]["paragraphs"] = 5
                reading["ideas"][0]["paragraphs"] = [1, 2]
                reading["ideas"][1]["paragraphs"] = [4, 4]
                reading["ideas"][2]["paragraphs"] = [5, 5]
            venue.change_reading("r1", leave_out)
            venue.assert_reported(self, "section 1: paragraph 3 is not covered")

    def test_roles_of_an_idea(self):
        # spec-example: venue-ursatz / roles of an idea
        readings = load_script("ursatz_readings")
        rows = [
            (["context", "contrast", "claim"], []),
            (["context", "context", "claim"], ["two neighbouring roles are equal"]),
            ([], ["the list of roles is empty"]),
        ]
        for roles, expected in rows:
            with self.subTest(roles=roles):
                self.assertEqual(readings.role_problems(roles), expected)
        with Venue() as venue:
            venue.change_reading("r1", lambda reading: reading["ideas"][0].update(roles=["context", "context"]))
            venue.assert_reported(self, "two neighbouring roles are equal")

    def test_sections_are_numbered_in_order(self):
        with Venue() as venue:
            venue.change_reading("r1", lambda reading: reading["sections"][1].update(n=3))
            venue.assert_reported(self, "the sections are not numbered")


class Patterns(unittest.TestCase):
    """Requirements: A pattern is a test on a sequence of labels; Pattern counts are recomputed from the readings."""

    def setUp(self):
        self.patterns = load_script("ursatz_patterns")
        self.readings = load_script("ursatz_readings")

    def test_tests_on_a_sequence(self):
        # spec-example: venue-ursatz / tests on a sequence
        sequence = ["introduction", "method", "theory", "simulation", "discussion"]
        rows = [
            ("contains", ["simulation", "introduction"], True),
            ("contains", ["application"], False),
            ("order", ["introduction", "theory", "discussion"], True),
            ("order", ["theory", "method"], False),
            ("first", ["introduction", "method"], True),
            ("first", ["method"], False),
            ("last", ["discussion"], True),
            ("last", ["simulation", "discussion"], True),
            ("last", ["theory", "discussion"], False),
        ]
        for test, values, expected in rows:
            with self.subTest(test=test, values=values):
                self.assertEqual(self.patterns.passes(test, values, sequence), expected)

    def test_the_sequence_of_an_article_at_each_level(self):
        # spec-example: venue-ursatz / the sequence of an article at each level
        reading = {"sections": [{"n": 1, "kind": "introduction"}, {"n": 2, "kind": "method"},
                                {"n": 3, "kind": "method"}, {"n": 4, "kind": "discussion"}],
                   "ideas": [{"section": 1, "function": "background", "roles": ["context", "contrast"]},
                             {"section": 1, "function": "gap", "roles": ["contrast", "question"]},
                             {"section": 1, "function": "background", "roles": ["context"]},
                             {"section": 2, "function": "aim", "roles": ["claim"]},
                             {"section": 2, "function": "method-decision", "roles": ["definition"]},
                             {"section": 3, "function": "method-decision", "roles": ["support"]},
                             {"section": 3, "function": "result", "roles": ["claim"]}]}
        self.assertEqual(self.readings.section_sequence(reading), ["introduction", "method", "method", "discussion"])
        self.assertEqual(self.readings.idea_sequence(reading, "method"), ["aim", "method-decision", "result"])
        self.assertEqual(self.readings.role_sequence(reading, "introduction", "background"), ["context", "contrast"])
        self.assertIsNone(self.readings.role_sequence(reading, "introduction", "aim"))

    def test_class_of_a_pattern_at_threshold_0_8(self):
        # spec-example: venue-ursatz / class of a pattern at threshold 0.8
        rows = [(16, 20, "common"), (15, 20, "other"), (4, 5, "common"), (4, 4, "counts-only"),
                (0, 0, "counts-only"), (0, 7, "other")]
        for n, total, expected in rows:
            with self.subTest(n=n, N=total):
                self.assertEqual(self.patterns.classify(n, total, 0.8), expected)

    def test_which_articles_are_applicable(self):
        # spec-example: venue-ursatz / which articles are applicable
        with Venue() as venue:
            counts = {c["id"]: c for c in self.patterns.evaluate_all(venue.listed(), check.first_readings(venue.paths, venue.listed()))}
            # read regular articles only: five of them; the short and the not-obtained ones do not count
            self.assertEqual((counts["R1"]["n"], counts["R1"]["N"], counts["R1"]["class"]), (4, 5, "common"))
            self.assertEqual(counts["R1"]["failing"], [venue.names["r4"]])
            self.assertEqual((counts["R2"]["n"], counts["R2"]["N"], counts["R2"]["class"]), (3, 5, "other"))
            self.assertEqual((counts["R3"]["n"], counts["R3"]["N"], counts["R3"]["class"]), (5, 5, "common"))
            self.assertEqual((counts["S1"]["n"], counts["S1"]["N"], counts["S1"]["class"]), (2, 2, "counts-only"))

        def discussion_pattern(listed):
            listed["patterns"].append({"id": "R4", "type": "regular", "level": "idea", "section_kind": "discussion",
                                       "test": "first", "values": ["limitation"], "statement": "Limits come first."})
            listed["patterns"].append({"id": "R5", "type": "regular", "level": "role", "section_kind": "introduction",
                                       "idea_function": "gap", "test": "contains", "values": ["question"],
                                       "statement": "A gap asks a question."})

        with Venue(document=False) as venue:
            venue.change_list(discussion_pattern)
            # r4 has no discussion section; give r5 a discussion section with no paragraph
            def empty_discussion(reading):
                reading["sections"][4]["paragraphs"] = 0
                reading["ideas"] = [i for i in reading["ideas"] if i["section"] != 5]
            venue.change_reading("r5", empty_discussion)
            counts = {c["id"]: c for c in self.patterns.evaluate_all(venue.listed(), check.first_readings(venue.paths, venue.listed()))}
            self.assertEqual((counts["R4"]["n"], counts["R4"]["N"]), (3, 3))
            # r4 and r5 have an introduction with no idea of the function gap
            self.assertEqual((counts["R5"]["n"], counts["R5"]["N"]), (3, 3))

    def test_a_pattern_at_the_threshold(self):
        self.assertEqual(self.patterns.classify(16, 20, 0.8), "common")

    def test_pattern_problems(self):
        def no_section_kind(listed):
            del listed["patterns"][1]["section_kind"]

        def unknown_value(listed):
            listed["patterns"][0]["values"] = ["epilogue"]

        def unknown_type(listed):
            listed["patterns"][0]["type"] = "letter"

        def same_id(listed):
            listed["patterns"][1]["id"] = "R1"

        def count_in_statement(listed):
            listed["patterns"][0]["statement"] = "Ends with a discussion in 4/5 articles."

        rows = [(no_section_kind, "section_kind"), (unknown_value, "`epilogue`"), (unknown_type, "`letter`"),
                (same_id, "R1 appears twice"), (count_in_statement, "4/5")]
        for change, phrase in rows:
            with self.subTest(case=change.__name__), Venue(document=False) as venue:
                venue.change_list(change)
                venue.assert_reported(self, phrase)

    def test_tabulate_prints_the_distinct_sequences(self):
        with Venue() as venue:
            status, text = run_main(check, ["ursatz_check.py", "tabulate", VENUE_ID, "--root", str(venue.root)])
            self.assertEqual(status, 0)
            self.assertIn("4\tintroduction, method, theory, simulation, discussion", text)
            self.assertIn("1\tintroduction, method, theory, simulation", text.splitlines())
            self.assertIn("3\tbackground, gap, aim", text)
            self.assertIn("2\tbackground, aim", text)


class Document(unittest.TestCase):
    """Requirement: The document shows counts only inside its generated block."""

    def test_two_renderings_are_the_same_bytes(self):
        render = load_script("ursatz_render")
        with Venue() as one, Venue() as two:
            first = render.render(one.root, VENUE_ID)
            self.assertEqual(first, render.render(one.root, VENUE_ID))
            self.assertEqual(first, render.render(two.root, VENUE_ID))
            for expected in ("| R1 | section | 4/5 |", "| R2 | idea | 3/5 |", "| R3 | role | 5/5 |",
                             "| S1 | section | 2/2 |", core.key_of(one.names["r4"])):
                self.assertIn(expected, first)

    def test_a_block_edited_by_hand_is_reported(self):
        with Venue() as venue:
            text = venue.paths.document.read_text(encoding="utf-8")
            self.assertIn("| 4/5 |", text)
            venue.paths.document.write_text(text.replace("| 4/5 |", "| 5/5 |", 1), encoding="utf-8")
            venue.assert_reported(self, "the generated block differs from the rendering")

    def test_markers(self):
        with Venue() as venue:
            text = venue.paths.document.read_text(encoding="utf-8")
            venue.paths.document.write_text(text.replace("<!-- ursatz:generated:end -->\n", ""), encoding="utf-8")
            venue.assert_reported(self, "ursatz:generated:end")

    def test_count_tokens_outside_the_generated_block(self):
        # spec-example: venue-ursatz / count tokens outside the generated block
        render = load_script("ursatz_render")
        rows = [
            ("17/20 of the regular papers", ["17/20"]),
            ("17 / 20", ["17 / 20"]),
            ("85% of the sample", ["85%"]),
            ("85.5 % of the sample", ["85.5 %"]),
            ("17 of 20 articles", ["17 of 20"]),
            ("17 out of 20", ["17 out of 20"]),
            ("https://doi.org/10.1234/2025.001", []),
            ("sampled on 2026-12-15", []),
            ("section 2/3 of flow-0.1.3/docs", ["2/3"]),
            ("(pattern R1)", []),
            ("open with the literature in 17/20.", ["17/20"]),
            ("4/5. Next", ["4/5"]),
            ("85％ 的文章", ["85％"]),
            ("17／20 篇", ["17／20"]),
            ("version 1.2/3.4 of the tool", []),
        ]
        for text, expected in rows:
            with self.subTest(text=text):
                self.assertEqual(render.count_tokens(text), expected)

    def test_a_count_in_the_prose(self):
        with Venue() as venue:
            prose = DOCUMENT_PROSE.replace("Not every introduction names a gap",
                                           "Most introductions (17/20) open with the state of the literature")
            write_document(venue.root, prose)
            found = venue.problems()
            line = next(l for l in found if "17/20" in l)
            self.assertIn("line 12", line)

    def test_pattern_citations(self):
        # spec-example: venue-ursatz / pattern citations
        def document(body):
            return "# Ursatz of the Journal of Examples\n\n" + body + \
                "\n\n<!-- ursatz:generated:start -->\n{block}<!-- ursatz:generated:end -->\n"

        rows = [
            ("## Ursatz of regular papers\n\nEnds with a discussion (pattern R1).", None),
            ("## Ursatz of regular papers\n\nNames a gap (pattern R2).", "R2 is not common"),
            ("## Variants\n\nNames a gap (pattern R2).", None),
            ("## The Ursatz in short\n\nNames a gap (pattern R2).", None),
            ("## Ursatz of regular papers\n\nText.\n\n## Variants\n\nNames a gap (pattern R2).", None),
            ("## Ursatz\n\n### Short papers\n\nOpens with an introduction (pattern S1).", "S1 is not common"),
            ("## Ursatz of regular papers\n\n### Ursatz in detail\n\nText.\n\n### Variants\n\nNames a gap (pattern R2).",
             "R2 is not common"),
            ("## Variants\n\nSomething else (pattern Z9).", "Z9 is not a pattern"),
            ("## Variants\n\nTwo at once (patterns R2 and R1).", "is not a pattern citation"),
            ("## Variants\n\nCapitalised (Pattern R2).", "is not a pattern citation"),
            ("## Variants\n\nTwo ids (pattern R2, R1).", "is not a pattern citation"),
            ("  ## Ursatz of regular papers\n\nNames a gap (pattern R2).", "R2 is not common"),
        ]
        for body, phrase in rows:
            with self.subTest(body=body), Venue() as venue:
                write_document(venue.root, document(body))
                if phrase is None:
                    self.assertEqual(venue.problems(), [])
                else:
                    venue.assert_reported(self, phrase)


class SecondReadings(unittest.TestCase):
    """Requirement: Second readings are compared with first readings."""

    def setUp(self):
        self.render = load_script("ursatz_render")

    def test_two_readings_that_disagree_on_one_paragraph(self):
        first = {"sections": [{"n": 1, "kind": "introduction", "paragraphs": 3},
                              {"n": 2, "kind": "discussion", "paragraphs": 2}],
                 "ideas": [{"section": 1, "paragraphs": [1, 2], "function": "background", "roles": ["context"]},
                           {"section": 1, "paragraphs": [3, 3], "function": "aim", "roles": ["claim"]},
                           {"section": 2, "paragraphs": [1, 2], "function": "limitation", "roles": ["scope", "claim"]}]}
        second = {"sections": first["sections"],
                  "ideas": [{"section": 1, "paragraphs": [1, 1], "function": "background", "roles": ["context"]},
                            {"section": 1, "paragraphs": [2, 3], "function": "aim", "roles": ["claim"]},
                            {"section": 2, "paragraphs": [1, 2], "function": "limitation", "roles": ["scope"]}]}
        self.assertEqual(self.render.compare(first, second),
                         {"comparable": True, "sections": 2, "kinds_agree": 2, "sections_not_comparable": 0,
                          "paragraphs": 5, "functions_agree": 4, "ideas_same_paragraphs": 1, "first_roles_agree": 1})
        second["ideas"][2]["roles"] = ["claim", "scope"]
        self.assertEqual(self.render.compare(first, second)["first_roles_agree"], 0)

    def test_what_is_compared(self):
        # spec-example: venue-ursatz / what is compared
        def reading(kinds, paragraphs):
            return {"sections": [{"n": i + 1, "kind": k, "paragraphs": p}
                                 for i, (k, p) in enumerate(zip(kinds, paragraphs))],
                    "ideas": [{"section": i + 1, "paragraphs": [1, p], "function": "background"}
                              for i, p in enumerate(paragraphs) if p]}
        five, six = ["introduction"] * 5, ["introduction"] * 6
        self.assertFalse(self.render.compare(reading(five, [1] * 5), reading(six, [1] * 6))["comparable"])
        result = self.render.compare(reading(["introduction", "method"], [2, 4]),
                                     reading(["introduction", "method"], [2, 5]))
        self.assertEqual((result["sections"], result["kinds_agree"], result["sections_not_comparable"],
                          result["paragraphs"]), (2, 2, 1, 2))
        result = self.render.compare(reading(["introduction"], [2]), reading(["background"], [2]))
        self.assertEqual((result["sections"], result["kinds_agree"]), (1, 0))

    def test_second_readings_a_complete_ursatz_needs(self):
        # spec-example: venue-ursatz / second readings a complete Ursatz needs
        rows = [(20, 4), (10, 2), (6, 2), (3, 2), (1, 1), (0, 0)]
        for read, needed in rows:
            with self.subTest(read=read):
                self.assertEqual(self.render.second_readings_needed(read), needed)

    def test_which_articles_need_a_second_reading(self):
        # spec-example: venue-ursatz / which articles need a second reading
        # five regular articles were read (r1..r5), so two are needed: the last two in frame order
        with Venue() as venue:
            self.assertEqual([l for l in venue.problems(complete=True) if "second reading" in l], [])
        with Venue() as venue:        # r1 has one too: allowed
            core.write_yaml(venue.reading_path("r1", second=True), invented_reading(venue.names["r1"]))
            write_document(venue.root)
            self.assertEqual(venue.problems(complete=True), [])
        with Venue() as venue:        # only r1 and r2 have one
            for name in ("r1", "r2"):
                variant = "standard"
                core.write_yaml(venue.reading_path(name, second=True), invented_reading(venue.names[name], variant))
            for name in ("r4", "r5"):
                venue.reading_path(name, second=True).unlink()
            write_document(venue.root)
            found = [l for l in venue.problems(complete=True) if "second reading" in l]
            self.assertEqual(len(found), 2)
            self.assertTrue(any(venue.names["r4"] in l for l in found) and any(venue.names["r5"] in l for l in found))
            self.assertEqual([l for l in venue.problems() if "second reading" in l], [])
        with Venue() as venue:        # only r5 has one
            venue.reading_path("r4", second=True).unlink()
            write_document(venue.root)
            found = [l for l in venue.problems(complete=True) if "second reading" in l]
            self.assertEqual(len(found), 1)
            self.assertIn(venue.names["r4"], found[0])

    def test_the_agreement_table_of_the_test_venue(self):
        with Venue() as venue:
            text = self.render.render(venue.root, VENUE_ID)
            self.assertIn("| regular | 2 | 0 | 9 | 9 | 1 | 15 | 14 | 9 | 9 |", text)
            self.assertIn("| short | 2 | 1 | 2 | 2 | 0 | 3 | 3 | 2 | 2 |", text)

    def test_a_second_reading_follows_the_same_rules(self):
        with Venue() as venue:
            venue.change_reading("r5", lambda reading: reading["sections"][0].update(kind="numerical"), second=True)
            venue.assert_reported(self, ".second.yaml", "`numerical` is not a section kind")


class ExitStatus(unittest.TestCase):
    """Requirement: The Ursatz checker exits non-zero when it reports a problem."""

    def run_check(self, venue, *args, venue_id=VENUE_ID):
        return run_main(check, ["ursatz_check.py", *args, venue_id, "--root", str(venue.root)])

    def test_exit_status_of_the_ursatz_checker(self):
        # spec-example: venue-ursatz / exit status of the Ursatz checker
        def pending(venue):
            venue.change_list(lambda listed: venue.article(listed, "s3").update(status="pending"))
            write_document(venue.root)      # the status table of the block follows the sample list

        def provisional(venue):
            venue.change_list(lambda listed: listed["scheme"].update(status="provisional"))
            write_document(venue.root)

        def stopped_early(venue):       # quota 5, three read, none pending, candidates left
            def change(listed):
                for name in ("r4", "r5"):
                    listed["articles"].remove(venue.article(listed, name))
            venue.change_list(change)
            for name in ("r4", "r5"):
                venue.reading_path(name).unlink()
                venue.reading_path(name, second=True).unlink()
            for name in ("r2", "r3"):
                core.write_yaml(venue.reading_path(name, second=True), invented_reading(venue.names[name]))
            # with three articles read no pattern is common any more, so the prose cites none under Ursatz:
            # the venue is otherwise clean, and the draw is the only thing that keeps it from being complete
            write_document(venue.root, PLAIN_PROSE)
            venue.case.assertEqual(venue.problems(), [])
            only = venue.problems(complete=True)
            venue.case.assertEqual(len(only), 1, only)
            venue.case.assertIn("the draw of regular has not ended", only[0])

        def no_candidate_left(venue):   # quota 5, the two other regular candidates were not obtained
            def change(listed):
                rows = core.read_frame(venue.paths.frame)
                taken = {a["doi"] for a in listed["articles"]}
                for row in core.candidates(rows, "regular"):
                    if row["doi"] not in taken:
                        listed["articles"].append({"doi": row["doi"], "type": "regular", "status": "not-obtained"})
            venue.change_list(change)
            write_document(venue.root)

        def no_document(venue):
            venue.paths.document.unlink()

        def unknown_label(venue):
            venue.change_reading("r1", lambda reading: reading["sections"][0].update(kind="numerical"))

        rows = [
            (None, ["check", "--complete"], 0),
            (pending, ["check"], 0),
            (pending, ["check", "--complete"], 1),
            (provisional, ["check", "--complete"], 1),
            (stopped_early, ["check", "--complete"], 1),
            (no_candidate_left, ["check", "--complete"], 0),
            (no_document, ["check"], 0),
            (no_document, ["check", "--complete"], 1),
            (unknown_label, ["check"], 1),
            (unknown_label, ["render"], 1),
        ]
        for change, args, expected in rows:
            with self.subTest(case=getattr(change, "__name__", "complete"), args=args), Venue() as venue:
                venue.case = self
                if change is not None:
                    change(venue)
                status, text = self.run_check(venue, *args)
                self.assertEqual(status, expected, text)
                if change is pending and expected == 1:
                    self.assertIn(venue.names["s3"], text)
                if expected == 0 and args[0] == "check":
                    self.assertEqual(text, "")

    def test_a_value_of_the_wrong_shape_is_a_problem_line_not_a_traceback(self):
        # spec-example: venue-ursatz / exit status of the Ursatz checker
        changes = [lambda l: l["articles"][0].update(doi=["10.1234/example.2025.001"]),
                   lambda l: l["articles"][0].update(type=["regular"]),
                   lambda l: l["patterns"][0].update(type={"a": 1})]
        for change in changes:
            with Venue() as venue:
                venue.change_list(change)
                status, text = self.run_check(venue, "check")
                self.assertEqual(status, 1, text)
                self.assertNotIn("Traceback", text)

    def test_a_document_that_was_not_checked_says_so(self):
        with Venue() as venue:
            prose = DOCUMENT_PROSE.replace("Short papers were too few to say (pattern S1).", "Unknown (pattern Z9).")
            write_document(venue.root, prose)
            venue.assert_reported(self, "Z9 is not a pattern")
            venue.change_list(lambda listed: listed["articles"][0].update(note="see /Users/someone/x"))
            venue.assert_reported(self, "the value is a local path", "were not checked")

    def test_input_the_checker_cannot_use(self):
        # spec-example: venue-ursatz / exit status of the Ursatz checker
        with Venue() as venue:
            status, text = self.run_check(venue, "check", venue_id="journal-of-examples")
            self.assertEqual((status, text), (2, ""))
            venue.paths.sample_list.write_text("articles: [unclosed\n", encoding="utf-8")
            status, text = self.run_check(venue, "check")
            self.assertEqual((status, text), (2, ""))
            venue.paths.sample_list.unlink()
            status, text = self.run_check(venue, "check")
            self.assertEqual((status, text), (2, ""))


if __name__ == "__main__":
    unittest.main()
