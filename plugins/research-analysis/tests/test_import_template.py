"""The import template writes one raw CSV per sheet.

spec-example: analysis-setup / sheet names, cells and headers
spec-example: analysis-setup / the workbook cannot be chosen
spec-example: analysis-setup / cells that are not text
spec-example: analysis-setup / files that are not counted as workbooks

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
            self.assertIn("share the file name ab", result.stderr)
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

    def test_a_missing_argument_is_named(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp)
            (project / "data" / "rawdata").mkdir(parents=True)
            result = run_template(project, "data/rawdata/missing.xlsx")
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("missing.xlsx", result.stderr)


def raw_data(project: Path) -> list[str]:
    return sorted(p.name for p in (project / "data" / "raw_data").iterdir())


@unittest.skipIf(MISSING, MISSING)
class ReadsCellsThatAreNotText(unittest.TestCase):
    """spec-example: analysis-setup / cells that are not text"""

    def test_a_date_becomes_its_excel_serial_number(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp)
            write_workbook(project / "data" / "rawdata" / "source.xlsx",
                           'list(d = data.frame(when = as.Date("2020-01-02")))')
            result = run_template(project)
            self.assertEqual(result.returncode, 0, result.stderr)
            lines = (project / "data" / "raw_data" / "d.csv").read_text(encoding="utf-8-sig").splitlines()
            self.assertEqual(lines, ["when", "43832"])

    def test_a_sheet_with_no_cells_holds_only_the_byte_order_mark(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp)
            write_workbook(project / "data" / "rawdata" / "source.xlsx",
                           'list(empty = data.frame(), s = data.frame(v = "1"))')
            result = run_template(project)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual((project / "data" / "raw_data" / "empty.csv").read_bytes(), b"\xef\xbb\xbf")

    def test_the_letter_of_an_empty_header_is_the_sheet_column(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp)
            path = project / "data" / "rawdata" / "source.xlsx"
            path.parent.mkdir(parents=True)
            # Column A left empty: the template reads from column A and drops it, so the empty header is column C.
            script = (
                'writexl::write_xlsx(list(s = data.frame(a = c(NA, NA), b = c("Study", "S1"), c = c(NA, "x"))), '
                f'path = "{path.as_posix()}", col_names = FALSE)'
            )
            subprocess.run(["Rscript", "-e", script], check=True, capture_output=True)
            result = run_template(project)
            self.assertEqual(result.returncode, 0, result.stderr)
            text = (project / "data" / "raw_data" / "s.csv").read_text(encoding="utf-8-sig")
            self.assertEqual(text.splitlines()[0], "Study,unnamed_C")

    @unittest.skipIf(not shutil.which("Rscript") or subprocess.run(
        ["Rscript", "-e", 'quit(status = !requireNamespace("openxlsx", quietly = TRUE))'],
        capture_output=True).returncode != 0, "R package openxlsx not installed")
    def test_a_leading_column_holding_only_an_empty_string_is_dropped(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp)
            path = project / "data" / "rawdata" / "source.xlsx"
            path.parent.mkdir(parents=True)
            # A1 holds the formula ="" (an empty string): readxl keeps column A, the probe of round 1 did not.
            script = (
                'library(openxlsx); wb <- createWorkbook(); addWorksheet(wb, "s"); '
                'writeFormula(wb, "s", x = \'=""\', startCol = 1, startRow = 1); '
                'writeData(wb, "s", "Study", startCol = 2, startRow = 1); '
                'writeData(wb, "s", "S1", startCol = 2, startRow = 2); '
                'writeData(wb, "s", "x", startCol = 3, startRow = 2); '
                f'saveWorkbook(wb, "{path.as_posix()}")'
            )
            subprocess.run(["Rscript", "-e", script], check=True, capture_output=True)
            result = run_template(project)
            self.assertEqual(result.returncode, 0, result.stderr)
            text = (project / "data" / "raw_data" / "s.csv").read_text(encoding="utf-8-sig")
            self.assertEqual(text.splitlines(), ["Study,unnamed_C", "S1,x"])

    def test_numbers_become_their_shortest_text(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp)
            write_workbook(project / "data" / "rawdata" / "source.xlsx", 'list(n = data.frame(v = c(12, 0.1, 1e20)))')
            result = run_template(project)
            self.assertEqual(result.returncode, 0, result.stderr)
            lines = (project / "data" / "raw_data" / "n.csv").read_text(encoding="utf-8-sig").splitlines()
            self.assertEqual(lines, ["v", "12", "0.1", "1E+20"])


@unittest.skipIf(MISSING, MISSING)
class SkipsFilesThatAreNotWorkbooks(unittest.TestCase):
    """spec-example: analysis-setup / files that are not counted as workbooks"""

    def check(self, names: dict[str, str], expected: list[str]) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp)
            for name, sheet in names.items():
                write_workbook(project / "data" / "rawdata" / name, f'list("{sheet}" = data.frame(v = "1"))')
            result = run_template(project)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(raw_data(project), expected)

    def test_an_excel_lock_file_is_skipped(self) -> None:
        self.check({"a.xlsx": "a", "~$a.xlsx": "lock"}, ["a.csv"])

    def test_an_upper_case_extension_counts(self) -> None:
        self.check({"A.XLSX": "upper"}, ["upper.csv"])

    def test_an_appledouble_file_is_skipped(self) -> None:
        self.check({"a.xlsx": "a", "._a.xlsx": "double"}, ["a.csv"])


if __name__ == "__main__":
    unittest.main()
