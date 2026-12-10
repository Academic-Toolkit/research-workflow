"""The conversion script runs marker per category folder and accounts for every input file.

spec-example: references-to-md / marker calls for three folders
spec-example: references-to-md / missing tool or folder
spec-example: references-to-md / two inputs, one converted
spec-example: references-to-md / library path passed to marker
spec-example: references-to-md / entries that are and are not categories
spec-example: references-to-md / marker fails for one category
spec-example: references-to-md / two inputs with one stem
spec-example: references-to-md / git warning
spec-example: references-to-md / files that are not converted
spec-example: references-to-md / stems that are and are not shared
spec-example: references-to-md / input files that are not ignored

No real marker runs here. A stand-in `marker` and `brew` go first on PATH. The stand-in marker is
interpreted by this test's own Python, not by a system shell: macOS removes DYLD_* variables when it
starts a protected system binary such as /bin/sh, so a shell stand-in could not show whether the
library path reached marker.
"""
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

PLUGIN = Path(__file__).resolve().parent.parent
SCRIPT = PLUGIN / "skills" / "references-to-md" / "scripts" / "convert_references.sh"
SYSTEM_PATH = "/usr/bin:/bin:/usr/sbin:/sbin"

# The stand-in records each call and the library path it saw, then writes <out>/<stem>/<stem>.md for
# every PDF or DOCX in the input folder whose name does not contain "Supplement".
STAND_IN_MARKER = f"""#!{sys.executable}
import os, sys
from pathlib import Path
src = Path(sys.argv[1])
out = Path(sys.argv[sys.argv.index("--output_dir") + 1])
log = Path(os.environ["STANDIN_LOG"])
fail = os.environ.get("STANDIN_FAIL")
with log.open("a", encoding="utf-8") as f:
    f.write("CALL " + " ".join(sys.argv[1:]) + "\\n")
    f.write("DYLD " + os.environ.get("DYLD_FALLBACK_LIBRARY_PATH", "<unset>") + "\\n")
if fail and src.name == fail:
    sys.exit(1)
for p in sorted(src.iterdir()):
    if p.suffix.lower() in (".pdf", ".docx") and "Supplement" not in p.name:
        target = out / p.stem / (p.stem + ".md")
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text("# Title\\n| arm | n |\\n| A | 10 |\\n", encoding="utf-8")
"""

STAND_IN_BREW = """#!/bin/sh
[ "$1" = "--prefix" ] && echo /opt/fakebrew
"""

FAILING_BREW = """#!/bin/sh
exit 1
"""


class Project:
    def __init__(self, with_marker: bool = True, with_brew: bool = False, failing_brew: bool = False) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name) / "project"
        self.root.mkdir()
        self.bin = Path(self.tmp.name) / "bin"
        self.bin.mkdir()
        self.log = Path(self.tmp.name) / "calls.log"
        self.log.touch()
        if with_marker:
            self._tool("marker", STAND_IN_MARKER)
        if with_brew:
            self._tool("brew", STAND_IN_BREW)
        if failing_brew:
            self._tool("brew", FAILING_BREW)
        self.extra_env: dict = {}

    def _tool(self, name: str, text: str) -> None:
        path = self.bin / name
        path.write_text(text, encoding="utf-8")
        path.chmod(0o755)

    def add(self, relative: str) -> None:
        path = self.root / "references" / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(b"%PDF-stand-in")

    def link(self, relative: str) -> None:
        """A link at references/<relative> to a PDF kept outside references/."""
        target = Path(self.tmp.name) / "elsewhere" / Path(relative).name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(b"%PDF-stand-in")
        path = self.root / "references" / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.symlink_to(target)

    def report(self) -> dict:
        lines = (self.root / "references" / "md" / "_report.tsv").read_text(encoding="utf-8").splitlines()[1:]
        return {(r.split("\t")[0], r.split("\t")[1]): r.split("\t")[2:] for r in lines}

    def env(self) -> dict:
        env = {k: v for k, v in os.environ.items() if not k.startswith("DYLD_")}
        env["PATH"] = f"{self.bin}:{SYSTEM_PATH}"
        env["STANDIN_LOG"] = str(self.log)
        # git must not read the developer's global or system ignore files (core.excludesFile)
        env["GIT_CONFIG_GLOBAL"] = "/dev/null"
        env["GIT_CONFIG_NOSYSTEM"] = "1"
        env.update(self.extra_env)
        return env

    def run(self) -> subprocess.CompletedProcess:
        return subprocess.run(
            ["bash", str(SCRIPT), str(self.root)], env=self.env(), capture_output=True, text=True
        )

    def run_with_library_path(self, value: str) -> subprocess.CompletedProcess:
        # Exported and sourced in one bash process, so no protected binary starts in between.
        command = f'export DYLD_FALLBACK_LIBRARY_PATH="{value}"; source "$0" "$1"'
        return subprocess.run(
            ["bash", "-c", command, str(SCRIPT), str(self.root)],
            env=self.env(), capture_output=True, text=True,
        )

    def calls(self) -> list[str]:
        return [l[5:] for l in self.log.read_text(encoding="utf-8").splitlines() if l.startswith("CALL ")]

    def library_paths(self) -> list[str]:
        return [l[5:] for l in self.log.read_text(encoding="utf-8").splitlines() if l.startswith("DYLD ")]

    def close(self) -> None:
        self.tmp.cleanup()


class ConvertsEveryCategory(unittest.TestCase):
    """spec-example: references-to-md / marker calls for three folders"""

    def test_marker_runs_once_per_category_in_sorted_order_and_never_on_md(self) -> None:
        p = Project()
        try:
            p.add("reviews/Review 2019.pdf")
            p.add("rct/Trial 2020.pdf")
            (p.root / "references" / "md").mkdir()
            result = p.run()
            self.assertEqual(result.returncode, 0, result.stderr)
            calls = p.calls()
            self.assertEqual(len(calls), 2)
            self.assertTrue(calls[0].startswith("references/rct --output_dir references/md/rct"))
            self.assertTrue(calls[1].startswith("references/reviews --output_dir references/md/reviews"))
            for call in calls:
                with self.subTest(call=call):
                    self.assertIn("--output_format markdown", call)
                    self.assertIn("--skip_existing", call)
        finally:
            p.close()


class StopsWhenToolOrFolderIsMissing(unittest.TestCase):
    """spec-example: references-to-md / missing tool or folder"""

    def test_no_marker_on_path(self) -> None:
        p = Project(with_marker=False)
        try:
            p.add("rct/Trial 2020.pdf")
            result = p.run()
            self.assertEqual(result.returncode, 1)
            self.assertIn("marker", result.stderr)
        finally:
            p.close()

    def test_no_references_folder(self) -> None:
        p = Project()
        try:
            result = p.run()
            self.assertEqual(result.returncode, 1)
            self.assertIn("references", result.stderr)
            self.assertEqual(p.calls(), [])
        finally:
            p.close()


class AccountsForEveryInput(unittest.TestCase):
    """spec-example: references-to-md / two inputs, one converted"""

    def test_report_rows_and_exit_status(self) -> None:
        p = Project()
        try:
            p.add("rct/Trial 2020.pdf")
            p.add("rct/Supplement.DOCX")
            result = p.run()
            self.assertEqual(result.returncode, 2)
            self.assertIn("rct/Supplement.DOCX: MISSING", result.stderr)
            report = (p.root / "references" / "md" / "_report.tsv").read_text(encoding="utf-8")
            rows = [line.split("\t") for line in report.splitlines()]
            self.assertEqual(rows[0], ["category", "file", "status", "bytes", "table_rows"])
            by_file = {r[1]: r for r in rows[1:]}
            md = p.root / "references" / "md" / "rct" / "Trial 2020" / "Trial 2020.md"
            self.assertEqual(by_file["Trial 2020.pdf"], ["rct", "Trial 2020.pdf", "ok", str(md.stat().st_size), "2"])
            self.assertEqual(by_file["Supplement.DOCX"], ["rct", "Supplement.DOCX", "MISSING", "0", "0"])
            self.assertEqual(len(rows), 3)
        finally:
            p.close()


class PassesTheHomebrewLibraryPath(unittest.TestCase):
    """spec-example: references-to-md / library path passed to marker"""

    def test_unset_becomes_the_homebrew_lib(self) -> None:
        p = Project(with_brew=True)
        try:
            p.add("rct/Trial 2020.pdf")
            result = p.run()
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(p.library_paths(), ["/opt/fakebrew/lib:/usr/local/lib:/usr/lib"])
        finally:
            p.close()

    def test_a_failing_brew_leaves_the_variable_unset(self) -> None:
        p = Project(failing_brew=True)
        try:
            p.add("rct/Trial 2020.pdf")
            result = p.run()
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(p.library_paths(), ["<unset>"])
        finally:
            p.close()

    def test_an_existing_value_is_kept_after_it(self) -> None:
        p = Project(with_brew=True)
        try:
            p.add("rct/Trial 2020.pdf")
            result = p.run_with_library_path("/usr/local/lib")
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(p.library_paths(), ["/opt/fakebrew/lib:/usr/local/lib"])
        finally:
            p.close()


class FindsCategories(unittest.TestCase):
    """spec-example: references-to-md / entries that are and are not categories"""

    def test_a_linked_folder_counts_and_a_dot_folder_does_not(self) -> None:
        p = Project()
        try:
            p.add("rct/Trial 2020.pdf")
            p.add(".cache/Hidden.pdf")
            elsewhere = Path(p.tmp.name) / "elsewhere"
            elsewhere.mkdir()
            (elsewhere / "Linked 2018.pdf").write_bytes(b"%PDF-stand-in")
            (p.root / "references" / "linked").symlink_to(elsewhere)
            result = p.run()
            self.assertEqual(result.returncode, 0, result.stderr)
            calls = [c.split(" --output_dir")[0] for c in p.calls()]
            self.assertEqual(calls, ["references/linked", "references/rct"])
            self.assertEqual(result.stderr, "")
        finally:
            p.close()

    def test_a_loose_file_is_named(self) -> None:
        p = Project()
        try:
            p.add("rct/Trial 2020.pdf")
            p.add("loose.pdf")
            result = p.run()
            self.assertIn("loose.pdf", result.stderr)
            self.assertEqual([c.split(" --output_dir")[0] for c in p.calls()], ["references/rct"])
        finally:
            p.close()


class KeepsGoingWhenMarkerFails(unittest.TestCase):
    """spec-example: references-to-md / marker fails for one category"""

    def test_other_categories_run_the_report_is_written_and_the_status_is_3(self) -> None:
        p = Project()
        try:
            p.add("aa/One.pdf")
            p.add("bb/Two.pdf")
            p.extra_env = {"STANDIN_FAIL": "aa"}
            result = p.run()
            self.assertEqual(result.returncode, 3, result.stderr)
            self.assertEqual([c.split(" --output_dir")[0] for c in p.calls()], ["references/aa", "references/bb"])
            self.assertIn("aa", result.stderr)
            report = (p.root / "references" / "md" / "_report.tsv").read_text(encoding="utf-8")
            self.assertIn("aa\tOne.pdf\tMISSING", report)
            self.assertIn("bb\tTwo.pdf\tok", report)
        finally:
            p.close()


class MarksSharedStems(unittest.TestCase):
    """spec-example: references-to-md / two inputs with one stem"""

    def test_inputs_sharing_a_stem_are_conflicts(self) -> None:
        p = Project()
        try:
            p.add("rct/Smith 2020.pdf")
            p.add("rct/Smith 2020.docx")
            p.add("rct/Jones 2021.pdf")
            p.add("rct/Jones 2021.png")
            result = p.run()
            self.assertEqual(result.returncode, 2, result.stderr)
            rows = [l.split("\t") for l in (p.root / "references" / "md" / "_report.tsv").read_text(encoding="utf-8").splitlines()[1:]]
            by_file = {r[1]: r for r in rows}
            self.assertEqual(by_file["Smith 2020.pdf"][2:], ["CONFLICT", "0", "0"])
            self.assertEqual(by_file["Smith 2020.docx"][2:], ["CONFLICT", "0", "0"])
            self.assertEqual(by_file["Jones 2021.pdf"][2], "CONFLICT")
            self.assertNotIn("Jones 2021.png", by_file)
            self.assertIn("rct/Smith 2020.pdf: CONFLICT", result.stderr)
            self.assertIn("delete references/md/<category>/<stem>/", result.stderr)
        finally:
            p.close()


class WarnsWhenNotIgnored(unittest.TestCase):
    """spec-example: references-to-md / git warning"""

    def run_in_git(self, gitignore: str | None) -> subprocess.CompletedProcess:
        p = Project()
        self.addCleanup(p.close)
        subprocess.run(["git", "init", "-q", str(p.root)], check=True)
        if gitignore is not None:
            (p.root / ".gitignore").write_text(gitignore, encoding="utf-8")
        p.add("rct/Trial 2020.pdf")
        return p.run()

    def test_no_gitignore_warns(self) -> None:
        result = self.run_in_git(None)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("references/md", result.stderr)
        self.assertIn(".gitignore", result.stderr)

    def test_an_ignored_folder_does_not_warn(self) -> None:
        result = self.run_in_git("references/\n")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn(".gitignore", result.stderr)


class NamesFilesNotConverted(unittest.TestCase):
    """spec-example: references-to-md / files that are not converted"""

    def test_a_dot_file_is_not_named_and_a_loose_pdf_is(self) -> None:
        p = Project()
        try:
            p.add("rct/a.pdf")
            p.add(".DS_Store")
            p.add("loose.pdf")
            result = p.run()
            self.assertIn("loose.pdf", result.stderr)
            self.assertNotIn(".DS_Store", result.stderr)
        finally:
            p.close()

    def test_a_file_in_a_subfolder_of_a_category_is_named(self) -> None:
        p = Project()
        try:
            p.add("rct/a.pdf")
            p.add("rct/2020/Nested.pdf")
            result = p.run()
            self.assertIn("rct/2020/Nested.pdf", result.stderr)
        finally:
            p.close()

    def test_a_link_to_a_folder_inside_a_category_is_named_and_not_followed(self) -> None:
        p = Project()
        try:
            p.add("rct/a.pdf")
            outside = Path(p.tmp.name) / "outside"
            outside.mkdir()
            (outside / "Far.pdf").write_bytes(b"%PDF-stand-in")
            (p.root / "references" / "rct" / "up").symlink_to(outside)
            result = p.run()
            self.assertIn("rct/up", result.stderr)
            self.assertNotIn("Far.pdf", result.stderr)
        finally:
            p.close()

    def test_a_loose_link_to_a_pdf_is_named(self) -> None:
        p = Project()
        try:
            p.add("rct/a.pdf")
            p.link("Linked.pdf")
            result = p.run()
            self.assertIn("Linked.pdf", result.stderr)
        finally:
            p.close()


class ComparesStems(unittest.TestCase):
    """spec-example: references-to-md / stems that are and are not shared"""

    def test_stems_differing_only_in_case_are_shared(self) -> None:
        p = Project()
        try:
            p.add("rct/jones.pdf")
            p.add("rct/Jones.docx")
            result = p.run()
            self.assertEqual(result.returncode, 2, result.stderr)
            report = p.report()
            self.assertEqual(report[("rct", "jones.pdf")][0], "CONFLICT")
            self.assertEqual(report[("rct", "Jones.docx")][0], "CONFLICT")
        finally:
            p.close()

    def test_a_file_marker_does_not_read_shares_nothing(self) -> None:
        p = Project()
        try:
            p.add("rct/Smith 2020.pdf")
            p.add("rct/Smith 2020.bib")
            p.add("rct/Notes.pdf")
            p.add("rct/Notes")
            result = p.run()
            self.assertEqual(result.returncode, 0, result.stderr)
            report = p.report()
            self.assertEqual(report[("rct", "Smith 2020.pdf")][0], "ok")
            self.assertEqual(report[("rct", "Notes.pdf")][0], "ok")
            self.assertNotIn(("rct", "Smith 2020.bib"), report)
        finally:
            p.close()

    def test_distinct_chinese_stems_are_not_shared_in_a_utf8_locale(self) -> None:
        p = Project()
        try:
            for name in ("甲", "乙", "一", "丁", "陳", "鄭"):
                p.add(f"rct/{name}.pdf")
            p.extra_env = {"LC_ALL": "en_US.UTF-8", "LANG": "en_US.UTF-8"}
            result = p.run()
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual({v[0] for v in p.report().values()}, {"ok"})
        finally:
            p.close()

    def test_a_link_to_a_pdf_is_a_row(self) -> None:
        p = Project()
        try:
            p.link("rct/Linked.pdf")
            result = p.run()
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(p.report()[("rct", "Linked.pdf")][0], "ok")
        finally:
            p.close()


class WarnsAboutInputsNotIgnored(unittest.TestCase):
    """spec-example: references-to-md / input files that are not ignored"""

    def test_a_linked_category_under_an_ignored_references_gives_no_warning(self) -> None:
        p = Project()
        try:
            subprocess.run(["git", "init", "-q", str(p.root)], check=True)
            (p.root / ".gitignore").write_text("references/\n", encoding="utf-8")
            p.add("rct/a.pdf")
            outside = Path(p.tmp.name) / "outside"
            outside.mkdir()
            (outside / "b.pdf").write_bytes(b"%PDF-stand-in")
            (p.root / "references" / "linked").symlink_to(outside)
            result = p.run()
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertNotIn("warning", result.stderr)
            self.assertNotIn("fatal", result.stderr)
        finally:
            p.close()

    def test_ignoring_only_the_output_names_the_inputs(self) -> None:
        p = Project()
        try:
            subprocess.run(["git", "init", "-q", str(p.root)], check=True)
            (p.root / ".gitignore").write_text("references/md/\n", encoding="utf-8")
            p.add("rct/Trial 2020.pdf")
            result = p.run()
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("references/rct/Trial 2020.pdf", result.stderr)
            self.assertNotIn("references/md", result.stderr)
        finally:
            p.close()


if __name__ == "__main__":
    unittest.main()
