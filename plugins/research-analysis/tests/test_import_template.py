"""The import template writes one raw CSV per sheet.

spec-example: analysis-setup / sheet names, cells and headers
spec-example: analysis-setup / the workbook cannot be chosen

The workbooks are written with writexl when the test runs, so no binary fixture is kept in git.
Every test is skipped, naming what is missing, when Rscript or one of the R packages is absent.
"""
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

PLUGIN = Path(__file__).resolve().parent.parent
TEMPLATE = PLUGIN / "skills" / "analysis-setup" / "templates" / "00_import_rawdata.R"
PACKAGES = ("readxl", "readr", "writexl")


def missing_r() -> str:
    """Return what is missing to run the template, or an empty string."""
    rscript = shutil.which("Rscript")
    if rscript is None:
        return "Rscript is not on PATH"
    probe = "cat(paste(Filter(function(p) !requireNamespace(p, quietly = TRUE), c({}))))".format(
        ", ".join(f'"{p}"' for p in PACKAGES)
    )
    out = subprocess.run([rscript, "-e", probe], capture_output=True, text=True)
    absent = out.stdout.strip()
    return f"R packages not installed: {absent}" if absent else ""


MISSING = missing_r()


def write_workbook(path: Path, sheets_r: str) -> None:
    """Write an xlsx with writexl; sheets_r is an R expression for a named list of data frames."""
    path.parent.mkdir(parents=True, exist_ok=True)
    script = f'writexl::write_xlsx({sheets_r}, path = "{path.as_posix()}")'
    subprocess.run(["Rscript", "-e", script], check=True, capture_output=True)


def run_template(project: Path, *args: str) -> subprocess.CompletedProcess:
    target = project / "R" / "00_import_rawdata.R"
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(TEMPLATE, target)
    return subprocess.run(
        ["Rscript", "R/00_import_rawdata.R", *args], cwd=project, capture_output=True, text=True
    )


# Sheet 1: a code with a leading zero. Sheet 2: a name with no ASCII letters.
# Sheet 3: a hyphen and spaces. (An empty header cell is tested on its own below.)
THREE_SHEETS = (
    'list('
    '"01 Studies" = data.frame(Study = c("007", "A"), Note = c("x", "y")), '
    '"摘要" = data.frame(v = "1"), '
    '"08 Previous Reviews Cross-check" = data.frame(Review = "R1"))'
)


@unittest.skipIf(MISSING, MISSING)
class ImportsEverySheet(unittest.TestCase):
    """spec-example: analysis-setup / sheet names, cells and headers"""

    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.project = Path(self.tmp.name)
        write_workbook(self.project / "data" / "rawdata" / "source.xlsx", THREE_SHEETS)

    def tearDown(self) -> None:
        self.tmp.cleanup()

    def read(self, name: str) -> bytes:
        return (self.project / "data" / "raw_data" / name).read_bytes()

    def test_sheet_names_become_slugs(self) -> None:
        result = run_template(self.project)
        self.assertEqual(result.returncode, 0, result.stderr)
        written = sorted(p.name for p in (self.project / "data" / "raw_data").iterdir())
        self.assertEqual(
            written, ["01_studies.csv", "08_previous_reviews_crosscheck.csv", "sheet_2.csv"]
        )

    def test_cells_are_read_as_text(self) -> None:
        run_template(self.project)
        self.assertIn(b"\n007,", self.read("01_studies.csv"))

    def test_every_file_begins_with_a_byte_order_mark(self) -> None:
        run_template(self.project)
        for path in (self.project / "data" / "raw_data").iterdir():
            with self.subTest(file=path.name):
                self.assertTrue(path.read_bytes().startswith(b"\xef\xbb\xbf"))

    def test_a_second_run_changes_no_byte(self) -> None:
        run_template(self.project)
        first = {p.name: p.read_bytes() for p in (self.project / "data" / "raw_data").iterdir()}
        run_template(self.project)
        second = {p.name: p.read_bytes() for p in (self.project / "data" / "raw_data").iterdir()}
        self.assertEqual(first, second)


@unittest.skipIf(MISSING, MISSING)
class NamesAnEmptyHeader(unittest.TestCase):
    """The empty-header row of the Example: a header cell left empty becomes unnamed_<letter>.

    spec-example: analysis-setup / sheet names, cells and headers
    """

    def test_an_empty_header_becomes_unnamed_and_its_column_letter(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp)
            # col_names = FALSE writes the header row as data, so the first row can hold an empty cell.
            path = project / "data" / "rawdata" / "source.xlsx"
            path.parent.mkdir(parents=True)
            script = (
                'writexl::write_xlsx(list(s = data.frame(a = c("Study", "S1"), b = c(NA, "x"))), '
                f'path = "{path.as_posix()}", col_names = FALSE)'
            )
            subprocess.run(["Rscript", "-e", script], check=True, capture_output=True)
            result = run_template(project)
            self.assertEqual(result.returncode, 0, result.stderr)
            text = (project / "data" / "raw_data" / "s.csv").read_text(encoding="utf-8-sig")
            self.assertEqual(text.splitlines()[0], "Study,unnamed_B")


@unittest.skipIf(MISSING, MISSING)
class RefusesWhenTheWorkbookCannotBeChosen(unittest.TestCase):
    """spec-example: analysis-setup / the workbook cannot be chosen"""

    def test_no_workbook(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp)
            (project / "data" / "rawdata").mkdir(parents=True)
            result = run_template(project)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("data/rawdata", result.stderr)

    def test_two_workbooks(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp)
            for name in ("a.xlsx", "b.xlsx"):
                write_workbook(project / "data" / "rawdata" / name, 'list(s = data.frame(v = "1"))')
            result = run_template(project)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("data/rawdata", result.stderr)

    def test_two_sheets_with_the_same_slug_write_nothing(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp)
            write_workbook(
                project / "data" / "rawdata" / "source.xlsx",
                'list("A-B" = data.frame(v = "1"), "AB" = data.frame(v = "2"))',
            )
            result = run_template(project)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("ab", result.stderr)
            raw = project / "data" / "raw_data"
            self.assertFalse(raw.exists() and any(raw.iterdir()))

    def test_an_explicit_workbook_argument_is_used(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp)
            for name in ("a.xlsx", "b.xlsx"):
                write_workbook(project / "data" / "rawdata" / name, f'list("{name[0]}" = data.frame(v = "1"))')
            result = run_template(project, "data/rawdata/b.xlsx")
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual([p.name for p in (project / "data" / "raw_data").iterdir()], ["b.csv"])


if __name__ == "__main__":
    unittest.main()
