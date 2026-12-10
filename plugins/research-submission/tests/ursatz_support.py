"""Shared helpers for the Ursatz tests. Everything here is invented.

The test venue is `test/journal-of-examples`; its DOIs sit under the prefix 10.1234.
No value is taken from a real article.
"""
import importlib.util
import sys
from pathlib import Path

PLUGIN = Path(__file__).resolve().parent.parent
SCRIPTS = PLUGIN / "scripts"
VENUE_ID = "test/journal-of-examples"

VENUE_RECORD = """\
schema_version: 1
id: test/journal-of-examples
kind: journal
family: test-journals
status: active
sources:
  - id: instructions
    role: supporting
    url: https://example.org/journal-of-examples/instructions
    fetch: {method: http}
    snapshot: {fetched_at: 2026-12-01, last_verified_at: 2026-12-01}
identity:
  name: Journal of Examples
  publisher: Test Press
  issn: {electronic: "1234-5678"}
requirements:
  refresh: {check_every: P6M, method: manual}
"""


def load_script(name):
    """Load scripts/<name>.py as a module, with the scripts directory importable."""
    if str(SCRIPTS) not in sys.path:
        sys.path.insert(0, str(SCRIPTS))
    spec = importlib.util.spec_from_file_location(name, SCRIPTS / f"{name}.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def make_root(root, record=VENUE_RECORD):
    """Lay out a plugin root with the schemas and the record of the test venue. Returns the venue dir."""
    root = Path(root)
    (root / "schema").mkdir(parents=True, exist_ok=True)
    for path in (PLUGIN / "schema").iterdir():
        if path.is_file():
            (root / "schema" / path.name).write_bytes(path.read_bytes())
    venue_dir = root / "venues" / "test"
    venue_dir.mkdir(parents=True, exist_ok=True)
    (venue_dir / "journal-of-examples.yaml").write_text(record, encoding="utf-8")
    return venue_dir


# ---------------------------------------------------------------- stored Crossref rows (invented)

def crossref_item(n, title=None, issue="1", volume="12", month=3):
    item = {"DOI": f"10.1234/EXAMPLE.2025.{n:03d}", "title": [title or f"A test for examples, part {n}"],
            "volume": volume, "published": {"date-parts": [[2025, month, 14]]}, "type": "journal-article"}
    if issue is not None:
        item["issue"] = issue
    return item


def stored_items():
    """Twelve works: ten research articles, one correction notice, one without an issue."""
    items = [crossref_item(n, issue=str(1 + n % 4), month=1 + n % 12) for n in range(1, 11)]
    items.append(crossref_item(11, title="Correction to: 'A test for examples, part 3'", issue="4"))
    items.append(crossref_item(12, issue=None))
    return items


def paged_fetch(items, page_size=5):
    """A stand-in for the network: answers Crossref cursor pages from stored items. Records the URLs."""
    pages = [items[i:i + page_size] for i in range(0, len(items), page_size)] + [[]]
    state = {"calls": []}

    def fetch(url):
        state["calls"].append(url)
        index = len(state["calls"]) - 1
        page = pages[min(index, len(pages) - 1)]
        return {"message": {"items": page, "next-cursor": f"cursor-{index + 1}", "total-results": len(items)}}

    fetch.calls = state["calls"]
    return fetch


# Article types of the test venue under the method `listing`: seven regular, three short.
TEST_TYPES = {f"10.1234/example.2025.{n:03d}": ("short" if n in (2, 5, 9) else "regular") for n in range(1, 11)}
