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


# ---------------------------------------------------------------- invented readings

REGULAR_SECTIONS = [("Introduction", "introduction", 3), ("A method for examples", "method", 2),
                    ("Properties", "theory", 1), ("Simulation study", "simulation", 2),
                    ("Discussion", "discussion", 1)]
REGULAR_IDEAS = [(1, [1, 1], "background", ["context", "contrast"]), (1, [2, 2], "gap", ["contrast", "question"]),
                 (1, [3, 3], "aim", ["claim", "transition"]), (2, [1, 2], "method-decision", ["definition", "support"]),
                 (3, [1, 1], "result", ["claim", "scope"]), (4, [1, 2], "result", ["claim", "example"]),
                 (5, [1, 1], "limitation", ["scope"])]
NO_GAP_INTRO = [(1, [1, 2], "background", ["context", "contrast"]), (1, [3, 3], "aim", ["claim", "transition"])]
SHORT_SECTIONS = [("Introduction", "introduction", 2), ("Findings", "results", 1)]
SHORT_IDEAS = [(1, [1, 2], "aim", ["claim"]), (2, [1, 1], "result", ["claim", "support"])]


def invented_reading(doi, variant="standard", version=1):
    """A reading of an invented article. Variants differ in ways the patterns of the test venue test."""
    sections, ideas = list(REGULAR_SECTIONS), list(REGULAR_IDEAS)
    if variant == "short":
        sections, ideas = list(SHORT_SECTIONS), list(SHORT_IDEAS)
    if "no-gap" in variant:
        ideas = NO_GAP_INTRO + [i for i in ideas if i[0] != 1]
    if "no-discussion" in variant:
        sections, ideas = sections[:4], [i for i in ideas if i[0] != 5]
    return {
        "doi": doi, "scheme_version": version, "pages": 6 if variant == "short" else 14,
        "quantities": {"tables": 1, "figures": 2, "references": 12 if variant == "short" else 30,
                       "abstract_structured": False},
        "sections": [{"n": n, "heading": heading, "kind": kind, "paragraphs": paragraphs}
                     for n, (heading, kind, paragraphs) in enumerate(sections, start=1)],
        "ideas": [{"section": s, "paragraphs": list(pair), "function": function, "roles": list(roles)}
                  for s, pair, function, roles in ideas],
    }


REGULAR_VARIANTS = ["standard", "standard", "standard", "no-gap-no-discussion", "no-gap"]
TEST_PATTERNS = [
    {"id": "R1", "type": "regular", "level": "section", "test": "last", "values": ["discussion"],
     "statement": "The article ends with a discussion section."},
    {"id": "R2", "type": "regular", "level": "idea", "section_kind": "introduction", "test": "order",
     "values": ["background", "gap", "aim"],
     "statement": "The introduction moves from background to a gap to the aim."},
    {"id": "R3", "type": "regular", "level": "role", "section_kind": "introduction", "idea_function": "aim",
     "test": "first", "values": ["claim"], "statement": "The aim opens with a claim."},
    {"id": "S1", "type": "short", "level": "section", "test": "first", "values": ["introduction"],
     "statement": "The article opens with an introduction."},
]
DOCUMENT_PROSE = """\
# Ursatz of the Journal of Examples

This describes articles the venue published. It is not a rule of the venue; where it differs from
the venue's instructions, the instructions prevail.

## Ursatz of regular papers

A regular paper ends with a discussion (pattern R1), and its aim opens with a claim (pattern R3).

## Variants

Not every introduction names a gap (pattern R2). Short papers were too few to say (pattern S1).

## Limits

The types were read from the issue listing. One short paper was not obtained.

<!-- ursatz:generated:start -->
{block}<!-- ursatz:generated:end -->
"""


# A document that cites no pattern in an Ursatz section: valid whatever the classes of the patterns are.
PLAIN_PROSE = """\
# Ursatz of the Journal of Examples

This describes articles the venue published. It is not a rule of the venue.

## Variants

What the sampled papers do is listed below (pattern R1) (pattern R2) (pattern R3) (pattern S1).

<!-- ursatz:generated:start -->
{block}<!-- ursatz:generated:end -->
"""


def build_complete_venue(root, document=True):
    """Run frame, draw and match on the test venue, put invented readings in place, and finish it.

    Returns (paths, {name: doi}) where the names are r1..r5 (regular, in frame order) and s1..s3 (short).
    """
    import contextlib
    import hashlib
    import io
    import tempfile
    from pathlib import Path

    core = load_script("ursatz_core")
    sample = load_script("ursatz_sample")
    root = Path(root)
    make_root(root)
    quiet = io.StringIO()
    with contextlib.redirect_stdout(quiet), contextlib.redirect_stderr(quiet):
        status = sample.cmd_frame(root, VENUE_ID, sampled_at="2026-12-15", seed=7, method="listing",
                                  type_source="issue listing of the test venue",
                                  quotas={"regular": 5, "short": "all"}, fetch=paged_fetch(stored_items()),
                                  today="2026-12-15")
        assert status == 0
        paths = core.paths(root, VENUE_ID)
        rows = core.read_frame(paths.frame)
        for row in rows:
            if not row["excluded"]:
                row["type"] = TEST_TYPES[row["doi"]]
        core.write_frame(paths.frame, rows)
        assert sample.cmd_draw(root, VENUE_ID) == 0

    listed = core.load_yaml(paths.sample_list)
    regular = [a["doi"] for a in listed["articles"] if a["type"] == "regular"]
    short = [a["doi"] for a in listed["articles"] if a["type"] == "short"]
    names = {f"r{i + 1}": doi for i, doi in enumerate(regular)}
    names.update({f"s{i + 1}": doi for i, doi in enumerate(short)})

    # invented PDF files outside the root, matched by name
    with tempfile.TemporaryDirectory() as texts:
        for doi in regular + short[:2]:
            (Path(texts) / f"{doi.rsplit('/', 1)[1]}.pdf").write_bytes(f"%PDF invented {doi}\n".encode())
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            assert sample.cmd_match(root, VENUE_ID, Path(texts)) == 0
    digests = {line.split("\t")[1]: line.split("\t")[3] for line in out.getvalue().splitlines()
               if line.startswith("matched\t")}
    assert f"missing\t{short[2]}" in out.getvalue().splitlines()

    variants = dict(zip(regular, REGULAR_VARIANTS))
    variants.update({doi: "short" for doi in short[:2]})
    for article in listed["articles"]:
        doi = article["doi"]
        if doi in variants:
            article.update({"status": "read", "read_at": "2026-12-16", "file_sha256": digests[doi]})
            core.write_yaml(paths.readings / f"{core.key_of(doi)}.yaml", invented_reading(doi, variants[doi]))
        else:
            article["status"] = "not-obtained"

    # second readings: the last two regular articles that were read, and both short ones
    def second(name, change):
        doi = names[name]
        reading = invented_reading(doi, variants[doi])
        change(reading)
        core.write_yaml(paths.readings / f"{core.key_of(doi)}.second.yaml", reading)

    def first_paragraph_is_a_gap(reading):       # one paragraph of r4 gets another function
        reading["ideas"][0:1] = [
            {"section": 1, "paragraphs": [1, 1], "function": "gap", "roles": ["contrast"]},
            {"section": 1, "paragraphs": [2, 2], "function": "background", "roles": ["context"]}]

    def a_third_paragraph_in_section_two(reading):   # the paragraphs of one section of r5 are not comparable
        reading["sections"][1]["paragraphs"] = 3
        reading["ideas"] = [dict(i, paragraphs=[1, 3]) if i["section"] == 2 else i for i in reading["ideas"]]

    def one_more_section(reading):                # s2 is not comparable at all
        reading["sections"].append({"n": 3, "heading": "Closing remarks", "kind": "discussion", "paragraphs": 0})

    second("r4", first_paragraph_is_a_gap)
    second("r5", a_third_paragraph_in_section_two)
    second("s1", lambda reading: None)
    second("s2", one_more_section)

    listed["scheme"]["status"] = "fixed"
    listed["patterns"] = [dict(p) for p in TEST_PATTERNS]
    core.write_yaml(paths.sample_list, listed)
    if document:
        write_document(root)
    return paths, names


def write_document(root, prose=DOCUMENT_PROSE):
    from pathlib import Path
    core = load_script("ursatz_core")
    render = load_script("ursatz_render")
    paths = core.paths(Path(root), VENUE_ID)
    paths.document.write_text(prose.format(block=render.render(Path(root), VENUE_ID)), encoding="utf-8")
