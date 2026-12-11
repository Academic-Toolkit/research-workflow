"""The Swift executable replaces the Python scripts with the same output (capability submission-cli, #42).

These tests build `cli/` with `swift build` and run each subcommand next to the script it replaces on the same
inputs. They are skipped where `swift` is not installed (the plugin supports macOS only).
"""
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

PLUGIN = Path(__file__).resolve().parent.parent
CLI = PLUGIN / "cli"
SCRIPTS = PLUGIN / "scripts"
FIXTURE = PLUGIN / "tests" / "fixtures" / "crossref_titles_page.json"
SUBCOMMANDS = ["title-census", "validate", "verify", "venue-table", "venue-topic-scan", "sample-review-times",
               "check-marketplace"]
_BINARY = None


def binary() -> Path:
    global _BINARY
    if _BINARY is None:
        build = subprocess.run(["swift", "build", "--package-path", str(CLI)], capture_output=True, text=True)
        if build.returncode != 0:
            raise AssertionError("swift build failed:\n" + build.stdout[-2000:] + build.stderr[-2000:])
        path = subprocess.run(["swift", "build", "--package-path", str(CLI), "--show-bin-path"],
                              capture_output=True, text=True, check=True).stdout.strip()
        _BINARY = Path(path) / "research-submission"
    return _BINARY


def both(script: str, subcommand: str, *args: str, env=None):
    environment = {**os.environ, "RESEARCH_SUBMISSION_ROOT": str(PLUGIN), **(env or {})}
    py = subprocess.run([sys.executable, str(SCRIPTS / script), *args], capture_output=True, text=True, env=environment)
    sw = subprocess.run([str(binary()), subcommand, *args], capture_output=True, text=True, env=environment)
    return py, sw


@unittest.skipUnless(shutil.which("swift"), "swift is not installed")
class SwiftCLI(unittest.TestCase):
    # spec-example: submission-cli / subcommands of the executable
    def test_subcommands_of_the_executable(self) -> None:
        result = subprocess.run([str(binary()), "--help"], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        for name in SUBCOMMANDS:
            with self.subTest(subcommand=name):
                self.assertRegex(result.stdout, rf"(?m)^\s+{re.escape(name)}\s")

    # spec-example: submission-cli / same output as the scripts
    def test_same_output_as_the_scripts(self) -> None:
        records = sorted(str(p.relative_to(PLUGIN / "venues").with_suffix("")) for p in (PLUGIN / "venues").rglob("*.yaml"))
        with tempfile.TemporaryDirectory() as cache:
            cases = [
                ("title_census.py", "title-census", ["--from-file", str(FIXTURE), "--json", "--like", "fusion"], {}),
                ("title_census.py", "title-census", ["--from-file", str(FIXTURE)], {}),
                ("title_census.py", "title-census", ["--issn", "0000-0000", "--next-url"],
                 {"RESEARCH_SUBMISSION_CACHE": cache}),
                ("title_census.py", "title-census", ["--issn", "12345"], {}),
                ("validate.py", "validate", [], {}),
                ("venue_table.py", "venue-table", ["--format", "markdown", *records], {}),
                ("venue_table.py", "venue-table", ["--format", "json", *records], {}),
                ("check_marketplace.py", "check-marketplace", ["--root", str(PLUGIN.parent.parent)], {}),
            ]
            for script, sub, args, env in cases:
                with self.subTest(command=f"{sub} {' '.join(args[:3])}"):
                    py, sw = both(script, sub, *args, env=env)
                    self.assertEqual(sw.returncode, py.returncode, sw.stderr)
                    self.assertEqual(sw.stdout, py.stdout)

    # spec-example: submission-cli / macOS only
    def test_macos_only(self) -> None:
        package = (CLI / "Package.swift").read_text(encoding="utf-8")
        self.assertRegex(package, r"platforms:\s*\[\s*\.macOS\(")
        self.assertNotRegex(package, r"\.(iOS|linux|windows|tvOS|watchOS)\b")
        self.assertIn("macOS only", (CLI / "README.md").read_text(encoding="utf-8"))


class SkillsKeepThePythonScripts(unittest.TestCase):
    # spec-example: submission-cli / skills keep the scripts until a release
    def test_skills_keep_the_scripts_until_a_release(self) -> None:
        pattern = re.compile(r"research-submission\s+(" + "|".join(map(re.escape, SUBCOMMANDS)) + r")\b")
        for skill in sorted((PLUGIN / "skills").glob("*/SKILL.md")):
            with self.subTest(skill=skill.parent.name):
                self.assertIsNone(pattern.search(skill.read_text(encoding="utf-8")))


if __name__ == "__main__":
    unittest.main()
