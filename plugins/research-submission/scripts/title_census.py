#!/usr/bin/env python3
"""How a journal writes its titles: read every title it has published and measure the forms.

choose-title 的資料來源。腳本只量、不寫標題，也**不連網**：頁面一律由使用者經 safari-browser
取回、存檔，腳本只讀存下的檔。排除非研究文章（封閉列舉的七類），把每個研究標題對六種寫法
逐一判定（一個標題可以有多種或沒有），報告字數四分位、各寫法的比例與例句；`--like` 列出含
指定字詞的已刊標題當前例。

用法:
  python3 scripts/title_census.py --issn 0006-3444 --next-url        # 下一頁的網址與存檔位置
  python3 scripts/title_census.py --issn 0006-3444 --json            # 讀存下的頁，量
  python3 scripts/title_census.py --issn 0006-3444 --like mixture --like identifiability
  python3 scripts/title_census.py --from-file page.json              # 任一份 Crossref works 回應
  python3 scripts/title_census.py --from-akashic query.json          # akashic query --journal … --json
  python3 scripts/title_census.py --issn 0006-3444 --entries new.json --skip-dois dry-run.txt

  --issn        讀快取資料夾（$RESEARCH_SUBMISSION_CACHE 或 ~/.cache/research-submission 底下的
                title-census/<ISSN>/）裡的 page-001.json、page-002.json…。最後一頁不滿 1000 筆才算
                完整；沒有頁、不完整或編號有缺時以 3 結束並給出下一頁的網址，--allow-incomplete
                才照樣量（報告寫 complete: false）。腳本從不刪除或覆寫頁。
  --next-url    與 --issn 一起用：印出下一頁的網址與存檔路徑（JSON）；完整時兩者是 null。
  --from-file   讀已取回的 Crossref works 回應（整頁 JSON 或 items 陣列），可重複。
  --from-akashic 讀 `akashic query --journal <刊名> --json` 的輸出。
  --like        可重複；列出包含所有字詞（不分大小寫）的研究標題，新的在前。
  --examples    --like 最多列幾篇（預設 10）。
  --entries     把有 DOI、標題、年份、刊名的條目寫成 akashic create-entry 的 JSON 陣列。
  --skip-dois   檔案裡出現的每個 DOI 都略過（可直接放 create-entry --dry-run 的輸出）。

限制：分類規則是英文標題的規則；比例的分母是全部研究標題，非英文標題多的期刊比例不可靠。
Crossref 的 type 不分研究與非研究，所以排除靠標題。只用標準庫。
"""
import argparse
import html
import json
import os
import re
import statistics
import sys
import urllib.parse
from pathlib import Path

API = "https://api.crossref.org"
ROWS = 1000
ISSN_RE = re.compile(r"[0-9]{4}-[0-9]{3}[0-9Xx]")
CURSOR_RE = re.compile(r"[A-Za-z0-9+/=_%-]{1,500}")
DOI_RE = re.compile(r"10\.[0-9]{4,9}/[^\s]+", re.I)
PAGE_RE = re.compile(r"page-([0-9]{3,})\.json")


class CensusError(Exception):
    """A stop with an exit status and a message."""

    def __init__(self, status: int, message: str):
        super().__init__(message)
        self.status = status


APOS = "['’]"
# Closed list: seven exclusion categories. No other title is excluded.
EXCLUSIONS = [
    ("correction", re.compile(
        r"^(correction$|correction to\b|correction:|correction notice\b|erratum\b|corrigendum\b"
        r"|publisher correction\b|author correction\b)", re.I)),
    ("retraction", re.compile(r"^(retraction|retracted|notice of retraction|expression of concern)\b", re.I)),
    ("letter", re.compile(
        r"letter to the editor"
        r"|^(letter to|comment on|commentary on|reply to|response to the letter|response to the comment"
        r"|response to letter|response to comment)\b"
        rf"|^authors?{APOS}s?\s+(reply|response)\b", re.I)),
    ("announcement", re.compile(r"^(announcements?$|issue information$|call for papers\b)", re.I)),
    ("editorial", re.compile(r"^editorial\b", re.I)),
    ("in-memoriam", re.compile(r"^(in memoriam|obituary)\b", re.I)),
]
# Closed list: six forms, each tested independently.
FORMS = ("colon", "design-suffix", "question", "declarative", "topic-colon", "versus")
DESIGN_SUFFIX = re.compile(
    r":\s*an?\s+[^:]*\b(study|analysis|trial|review|meta-analysis|series|cohort|survey|report)\s*$", re.I)
VERB_WORDS = (r"is|are|was|were|does|do|did|improves?|reduces?|increases?|decreases?|predicts?|shortens?|lowers?|"
              r"outperforms?|prevents?|leads? to|results? in")
VERB = re.compile(rf"(?<![A-Za-z0-9-])({VERB_WORDS})(?![A-Za-z0-9-])", re.I)
VERSUS = re.compile(r"\b(versus|vs)\b\.?", re.I)
PART_SPLIT = re.compile(r":|\s[–—-]\s")
TAG = re.compile(r"</?[A-Za-z][^<>]*>")


def clean(title: str) -> str:
    """Remove tags, unescape entities and collapse whitespace."""
    text = html.unescape(TAG.sub("", title or ""))
    return re.sub(r"\s+", " ", text.replace("​", "")).strip()


def exclusion_category(title: str):
    """The exclusion category of a title, or None for a research title."""
    text = clean(title)
    if not text:
        return "untitled"
    for name, pattern in EXCLUSIONS:
        if pattern.search(text):
            return name
    return None


def declarative_part(part: str) -> bool:
    """A part has a verb that is not its first word."""
    stripped = part.strip()
    return any(m.start() > 0 for m in VERB.finditer(stripped))


def forms(title: str) -> list:
    """The forms of a research title, in the order of FORMS."""
    text = clean(title)
    found = []
    if ":" in text:
        found.append("colon")
    suffix = DESIGN_SUFFIX.search(text)
    if suffix:
        found.append("design-suffix")
    question = "?" in text
    if question:
        found.append("question")
    body = text[:suffix.start()] if suffix else text
    if not question and any(declarative_part(part) for part in PART_SPLIT.split(body)):
        found.append("declarative")
    if ":" in text:
        head = text.split(":", 1)[0]
        if len(head.split()) <= 4 and not VERSUS.search(head):
            found.append("topic-colon")
    if VERSUS.search(text):
        found.append("versus")
    return found


def item_title(item: dict) -> str:
    title = item.get("title")
    if isinstance(title, list):
        title = next((t for t in title if isinstance(t, str)), "")
    return clean(title) if isinstance(title, str) else ""


def item_date(item: dict) -> tuple:
    if "date" in item:
        return item["date"]
    for key in ("published", "published-print", "published-online", "issued"):
        value = item.get(key)
        parts = value.get("date-parts") if isinstance(value, dict) else None
        first = parts[0] if isinstance(parts, list) and parts and isinstance(parts[0], list) else []
        numbers = []
        for p in first:
            if isinstance(p, int) and not isinstance(p, bool):
                numbers.append(p)
            else:
                break
        if numbers:
            return tuple(numbers)
    return (0,)


def item_key(item: dict) -> str:
    doi = item.get("DOI")
    if isinstance(doi, str) and doi:
        return "doi:" + doi.lower()
    key = item.get("key")
    return "key:" + key if isinstance(key, str) and key else ""


def items_of(data, source: str) -> list:
    """Items of a Crossref works response (whole page or bare list); every item must be an object."""
    items = None
    if isinstance(data, list):
        items = data
    elif isinstance(data, dict):
        message = data.get("message", data)
        if isinstance(message, dict) and isinstance(message.get("items"), list):
            items = message["items"]
    if items is None:
        raise CensusError(1, f"{source}: not a Crossref works response")
    for n, item in enumerate(items, 1):
        if not isinstance(item, dict):
            raise CensusError(1, f"{source}: item {n} is not a JSON object")
    return items


def read_json(path: Path):
    try:
        return json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError) as error:
        raise CensusError(1, f"{path}: {error}")
    except json.JSONDecodeError as error:
        raise CensusError(1, f"{path}: not JSON ({error.msg} at line {error.lineno})")


def load_items(paths) -> list:
    items = []
    for path in paths:
        items.extend(items_of(read_json(path), str(path)))
    return items


def load_akashic(path) -> list:
    """Items from `akashic query --json`: objects with title, year and citekey."""
    data = read_json(path)
    if not isinstance(data, list):
        raise CensusError(1, f"{path}: not the JSON list of akashic query")
    items = []
    for n, row in enumerate(data, 1):
        if not isinstance(row, dict):
            raise CensusError(1, f"{path}: item {n} is not a JSON object")
        year = row.get("year")
        items.append({"title": row.get("title") if isinstance(row.get("title"), str) else "",
                      "key": row.get("citekey") if isinstance(row.get("citekey"), str) else "",
                      "date": (year,) if isinstance(year, int) and not isinstance(year, bool) else (0,)})
    return items


def quartiles(values: list) -> dict:
    if not values:
        return {"median": None, "q1": None, "q3": None}
    if len(values) == 1:
        return {"median": values[0], "q1": values[0], "q3": values[0]}
    q1, median, q3 = statistics.quantiles(values, n=4, method="inclusive")
    return {"median": median, "q1": q1, "q3": q3}


def distinct_items(items: list) -> list:
    seen, unique = set(), []
    for item in items:
        key = item_key(item)
        if key and key in seen:
            continue
        if key:
            seen.add(key)
        unique.append(item)
    return unique


def census(items: list, like=(), examples: int = 10, complete=None) -> dict:
    unique = distinct_items(items)
    dois = {i["DOI"].lower() for i in unique if isinstance(i.get("DOI"), str) and i["DOI"]}
    excluded, research = {}, []
    for item in unique:
        category = exclusion_category(item_title(item))
        if category:
            excluded[category] = excluded.get(category, 0) + 1
        else:
            research.append(item)
    titles = [item_title(i) for i in research]
    form_report = {}
    for form in FORMS:
        hits = [t for t in titles if form in forms(t)]
        share = round(100 * len(hits) / len(titles), 1) if titles else 0.0
        form_report[form] = {"count": len(hits), "share": share, "examples": hits[:3]}
    report = {
        "items": len(items),
        "distinct": len(unique),
        "unique_dois": len(dois),
        "research": len(research),
        "excluded": excluded,
        "complete": complete,
        "words": quartiles(sorted(len(t.split()) for t in titles)),
        "forms": form_report,
    }
    if like:
        words = [w.lower() for w in like]
        hits = [i for i in research if all(w in item_title(i).lower() for w in words)]
        hits.sort(key=item_date, reverse=True)
        report["like"] = {"words": list(like), "found": len(hits),
                          "titles": [item_title(i) for i in hits[:examples]]}
    return report


def cache_root() -> Path:
    return Path(os.environ.get("RESEARCH_SUBMISSION_CACHE") or Path.home() / ".cache" / "research-submission")


def check_issn(issn: str) -> str:
    if not ISSN_RE.fullmatch(issn):
        raise CensusError(2, f"ISSN '{issn!r}' does not have the form 0000-0000 (digits, last may be X)")
    return issn.upper()


def page_url(issn: str, cursor: str) -> str:
    params = {"filter": "type:journal-article", "rows": str(ROWS), "cursor": cursor}
    return f"{API}/journals/{issn}/works?" + urllib.parse.urlencode(params)


def saved_pages(issn: str, root: Path) -> dict:
    """The state of the saved pages of an ISSN: items, complete, next url, next file, gap."""
    folder = root / "title-census" / issn
    numbered = {}
    if folder.is_dir():
        for path in folder.iterdir():
            m = PAGE_RE.fullmatch(path.name)
            if m:
                numbered[int(m.group(1))] = path
    count = max(numbered) if numbered else 0
    missing = [n for n in range(1, count + 1) if n not in numbered]
    state = {"folder": folder, "pages": len(numbered), "items": [], "complete": False,
             "missing": missing, "cursor": "*", "next_number": count + 1}
    if missing:
        state["next_number"] = missing[0]
        return state
    cursor = "*"
    for n in range(1, count + 1):
        data = read_json(numbered[n])
        items = items_of(data, str(numbered[n]))
        state["items"].extend(items)
        message = data.get("message") if isinstance(data, dict) else None
        cursor = message.get("next-cursor") if isinstance(message, dict) else None
        if n == count:
            if len(items) < ROWS:
                state["complete"] = True
            elif not isinstance(cursor, str) or not CURSOR_RE.fullmatch(cursor):
                raise CensusError(1, f"{numbered[n]}: next-cursor {cursor!r} does not have the expected shape")
            state["cursor"] = cursor
    return state


def next_answer(issn: str, state: dict) -> dict:
    if state["complete"]:
        return {"complete": True, "pages": state["pages"], "url": None, "save_as": None}
    path = state["folder"] / f"page-{state['next_number']:03d}.json"
    url = page_url(issn, state["cursor"]) if not state["missing"] else None
    return {"complete": False, "pages": state["pages"], "url": url, "save_as": str(path),
            "missing": [f"page-{n:03d}.json" for n in state["missing"]]}


def entry_of(item: dict):
    """A create-entry object for a Crossref item, or (None, reason)."""
    doi = item.get("DOI")
    title = item_title(item)
    date = item_date(item)
    journal = item.get("container-title")
    if isinstance(journal, list):
        journal = next((j for j in journal if isinstance(j, str) and j.strip()), None)
    if not isinstance(doi, str) or not doi:
        return None, "no DOI"
    if not title:
        return None, "no title"
    if date == (0,):
        return None, "no year"
    if not isinstance(journal, str) or not journal.strip():
        return None, "no journal name"
    authors = []
    for a in item.get("author") or []:
        if not isinstance(a, dict):
            continue
        parts = [a.get(k) for k in ("given", "family") if isinstance(a.get(k), str) and a.get(k).strip()]
        name = " ".join(parts) or (a.get("name") if isinstance(a.get("name"), str) else "")
        name = re.sub(r"\s+", " ", name).strip()
        if name:
            authors.append(name)
    fields = {"journaltitle": clean(journal)}
    for src, dst in (("volume", "volume"), ("issue", "number"), ("page", "pages"), ("article-number", "eid")):
        value = item.get(src)
        if isinstance(value, (str, int)) and str(value).strip():
            value = str(value).strip()
            fields[dst] = value.replace("-", "--") if dst == "pages" else value
    entry = {"type": "periodical-article", "title": title,
             "date": "-".join(f"{p:02d}" if i else str(p) for i, p in enumerate(date[:3])),
             "authors": authors, "doi": [doi], "fields": fields}
    return entry, None


def write_entries(items: list, out: Path, skip_file) -> str:
    skip = set()
    if skip_file:
        try:
            text = Path(skip_file).read_text(encoding="utf-8")
        except (OSError, UnicodeDecodeError) as error:
            raise CensusError(1, f"{skip_file}: {error}")
        skip = {m.group(0).rstrip(".,;:)]}>'\"」").lower() for m in DOI_RE.finditer(text)}
    entries, left = [], {}
    for item in distinct_items(items):
        doi = item.get("DOI")
        if isinstance(doi, str) and doi.lower() in skip:
            left["already in the store"] = left.get("already in the store", 0) + 1
            continue
        entry, reason = entry_of(item)
        if entry is None:
            left[reason] = left.get(reason, 0) + 1
            continue
        entries.append(entry)
    try:
        Path(out).write_text(json.dumps(entries, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    except OSError as error:
        raise CensusError(1, f"{out}: {error}")
    reasons = ", ".join(f"{n} {why}" for why, n in sorted(left.items())) or "none"
    return f"wrote {len(entries)} entries to {out}; left out: {reasons}"


def text_report(report: dict) -> str:
    lines = [f"items read: {report['items']}  distinct: {report['distinct']}  distinct DOIs: {report['unique_dois']}"
             f"  research titles: {report['research']}"]
    if report["complete"] is not None:
        lines.append("complete: " + ("yes" if report["complete"] else "NO — the census is partial"))
    if report["excluded"]:
        lines.append("excluded: " + ", ".join(f"{k} {v}" for k, v in sorted(report["excluded"].items())))
    w = report["words"]
    lines.append(f"words per title: median {w['median']} (quartiles {w['q1']}–{w['q3']})")
    lines.append("forms (a title may have several; shares of all research titles):")
    for form, entry in report["forms"].items():
        lines.append(f"  {form:14} {entry['count']:6}  {entry['share']:5.1f}%")
        for example in entry["examples"]:
            lines.append(f"      e.g. {example}")
    if "like" in report:
        like = report["like"]
        lines.append(f"titles containing {', '.join(like['words'])}: {like['found']} (newest first)")
        lines.extend(f"  - {t}" for t in like["titles"])
    return "\n".join(lines)


def non_negative(value: str) -> int:
    number = int(value)
    if number < 0:
        raise argparse.ArgumentTypeError("must be 0 or more")
    return number


def run(args) -> int:
    complete = None
    if args.issn is not None:
        issn = check_issn(args.issn)
        state = saved_pages(issn, cache_root())
        if args.next_url:
            print(json.dumps(next_answer(issn, state), ensure_ascii=False))
            return 0
        if not state["complete"] and not args.allow_incomplete:
            answer = next_answer(issn, state)
            if state["missing"]:
                raise CensusError(3, f"pages missing in {state['folder']}: {', '.join(answer['missing'])}; "
                                     f"fetch them again, or move the folder away and start from the first page")
            what = "no saved page" if not state["pages"] else f"the census is incomplete ({state['pages']} pages)"
            raise CensusError(3, f"{what}: fetch {answer['url']} through safari-browser and save it as "
                                 f"{answer['save_as']}, or pass --allow-incomplete")
        items, complete = state["items"], state["complete"]
    elif args.akashic:
        if args.entries:
            raise CensusError(2, "--entries needs Crossref pages (--issn or --from-file), not --from-akashic")
        items = load_akashic(args.akashic)
    else:
        if args.next_url:
            raise CensusError(2, "--next-url goes with --issn")
        items = load_items(args.files)
    if args.entries:
        print(write_entries(items, Path(args.entries), args.skip_dois), file=sys.stderr)
    report = census(items, like=args.like, examples=args.examples, complete=complete)
    print(json.dumps(report, ensure_ascii=False, indent=1) if args.json else text_report(report))
    return 0


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description="Measure how a journal writes its titles.")
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--issn")
    source.add_argument("--from-file", action="append", dest="files")
    source.add_argument("--from-akashic", dest="akashic")
    parser.add_argument("--next-url", action="store_true")
    parser.add_argument("--allow-incomplete", action="store_true")
    parser.add_argument("--like", action="append", default=[])
    parser.add_argument("--examples", type=non_negative, default=10)
    parser.add_argument("--entries")
    parser.add_argument("--skip-dois")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args(argv)
    try:
        return run(args)
    except CensusError as error:
        print(f"title_census: {error}", file=sys.stderr)
        return error.status


if __name__ == "__main__":
    sys.exit(main())
