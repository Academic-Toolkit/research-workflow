"""The conversion script runs marker per category folder and accounts for every input file.

spec-example: references-to-md / marker calls for three folders
spec-example: references-to-md / missing tool or folder
spec-example: references-to-md / two inputs, one converted
spec-example: references-to-md / library path passed to marker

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
with log.open("a", encoding="utf-8") as f:
    f.write("CALL " + " ".join(sys.argv[1:]) + "\\n")
    f.write("DYLD " + os.environ.get("DYLD_FALLBACK_LIBRARY_PATH", "<unset>") + "\\n")
for p in sorted(src.iterdir()):
    if p.suffix.lower() in (".pdf", ".docx") and "Supplement" not in p.name:
        target = out / p.stem / (p.stem + ".md")
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text("# Title\\n| arm | n |\\n| A | 10 |\\n", encoding="utf-8")
"""

STAND_IN_BREW = """#!/bin/sh
[ "$1" = "--prefix" ] && echo /opt/fakebrew
"""


class Project:
    def __init__(self, with_marker: bool = True, with_brew: bool = False) -> None:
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

    def _tool(self, name: str, text: str) -> None:
        path = self.bin / name
        path.write_text(text, encoding="utf-8")
        path.chmod(0o755)

    def add(self, relative: str) -> None:
        path = self.root / "references" / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(b"%PDF-stand-in")

    def env(self) -> dict:
        env = {k: v for k, v in os.environ.items() if not k.startswith("DYLD_")}
        env["PATH"] = f"{self.bin}:{SYSTEM_PATH}"
        env["STANDIN_LOG"] = str(self.log)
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
            self.assertIn("rct/Supplement.DOCX", result.stderr)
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
            self.assertEqual(p.library_paths(), ["/opt/fakebrew/lib"])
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


if __name__ == "__main__":
    unittest.main()
