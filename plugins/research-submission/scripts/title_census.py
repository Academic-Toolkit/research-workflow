#!/usr/bin/env python3
"""How a journal writes its titles: read every title it has published and measure the forms.

choose-title 的資料來源。腳本只量、不寫標題：排除非研究文章（封閉列舉的七類），把每個
研究標題對六種寫法逐一判定（一個標題可以有多種或沒有），報告字數四分位、各寫法的比例與
例句；`--like` 列出含指定字詞的已刊標題當前例。

用法:
  python3 scripts/title_census.py --issn 0006-3444 --json
  python3 scripts/title_census.py --issn 0006-3444 --like mixture --like identifiability
  python3 scripts/title_census.py --from-file page-1.json --from-file page-2.json

  --issn       以 ISSN 向 Crossref 分頁取該刊全部年份（每頁 1000 筆、請求之間至少停 1 秒、
               最多 --max-pages 頁）。取到的頁存在快取（$RESEARCH_SUBMISSION_CACHE 或
               ~/.cache/research-submission 底下的 title-census/<ISSN>/），同一 ISSN 再跑時
               直接讀快取；--refresh 才重抓。
  --from-file  讀已取回的 Crossref works 回應（整頁 JSON 或 items 陣列），可重複。
               經瀏覽器取回的頁存檔後用這個讀。
  --like       可重複；列出包含所有字詞（不分大小寫）的研究標題，新的在前。
  --examples   --like 最多列幾篇（預設 10）。

限制：分類規則是英文標題的規則，非英文標題的比例不可靠；Crossref 的 type 不分研究與
非研究，所以排除靠標題。設定 CROSSREF_MAILTO=<email> 可進 Crossref 的 polite pool。
只用標準庫。
"""
import argparse
import json
import os
import re
import statistics
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

API = "https://api.crossref.org"
ISSN_RE = re.compile(r"^[0-9]{4}-[0-9]{3}[0-9X]$")
CURSOR_RE = re.compile(r"^[A-Za-z0-9+/=_%-]{1,500}$")
PAUSE_SECONDS = 1.0

# Closed list: seven exclusion categories. No other title is excluded.
EXCLUSIONS = [
    ("correction", re.compile(r"^(correction|erratum|corrigendum)\b", re.I)),
    ("retraction", re.compile(r"^(retraction|retracted|expression of concern)\b", re.I)),
    ("letter", re.compile(r"^(letter|response to|reply to|comment on|answer to|authors[’']? (reply|response))\b"
                          r"|letter to the editor", re.I)),
    ("announcement", re.compile(r"^(announcements?$|call for papers\b)", re.I)),
    ("editorial", re.compile(r"^editorial\b", re.I)),
    ("in-memoriam", re.compile(r"^(in memoriam|obituary)\b", re.I)),
]
# Closed list: six forms, each tested independently.
FORMS = ("colon", "design-suffix", "question", "declarative", "topic-colon", "versus")
DESIGN_SUFFIX = re.compile(
    r":\s*an?\s+[^:]*\b(study|analysis|trial|review|meta-analysis|series|cohort|survey|report)\s*$", re.I)
VERBS = re.compile(
    r"\b(is|are|was|were|does|do|did|improves?|reduces?|increases?|decreases?|predicts?|shortens?|lowers?|"
    r"outperforms?|prevents?|leads? to|results? in)\b", re.I)
VERSUS = re.compile(r"\b(versus|vs)\b\.?", re.I)
PART_SPLIT = re.compile(r":|\s[–—-]\s")


def clean(title: str) -> str:
    """Remove markup and collapse whitespace."""
    text = re.sub(r"<[^>]+>", "", title or "")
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


def forms(title: str) -> list:
    """The forms of a research title, in the order of FORMS."""
    text = clean(title)
    found = []
    if ":" in text:
        found.append("colon")
    suffix = DESIGN_SUFFIX.search(text)
    if suffix:
        found.append("design-suffix")
    question = text.endswith("?")
    if question:
        found.append("question")
    body = text[:suffix.start()] if suffix else text
    if not question and any(VERBS.search(part) for part in PART_SPLIT.split(body)):
        found.append("declarative")
    if ":" in text:
        head = text.split(":", 1)[0]
        if len(head.split()) <= 4 and not VERSUS.search(head):
            found.append("topic-colon")
    if VERSUS.search(text):
        found.append("versus")
    return found


def item_title(item: dict) -> str:
    title = item.get("title") or [""]
    return clean(" ".join(title) if isinstance(title, list) else str(title))


def item_date(item: dict) -> tuple:
    for key in ("published", "published-print", "published-online", "issued"):
        parts = ((item.get(key) or {}).get("date-parts") or [[None]])[0]
        if parts and parts[0]:
            return tuple(int(p) for p in parts if p is not None)
    return (0,)


def items_of(data) -> list:
    """Items of a Crossref works response (whole page or bare list)."""
    if isinstance(data, list):
        return data
    if isinstance(data, dict):
        message = data.get("message", data)
        if isinstance(message, dict) and isinstance(message.get("items"), list):
            return message["items"]
    raise ValueError("not a Crossref works response")


def load_items(paths) -> list:
    items = []
    for path in paths:
        items.extend(items_of(json.loads(Path(path).read_text(encoding="utf-8"))))
    return items


def quartiles(values: list) -> dict:
    if not values:
        return {"median": None, "q1": None, "q3": None}
    if len(values) == 1:
        return {"median": values[0], "q1": values[0], "q3": values[0]}
    q1, median, q3 = statistics.quantiles(values, n=4, method="inclusive")
    return {"median": median, "q1": q1, "q3": q3}


def census(items: list, like=(), examples: int = 10) -> dict:
    seen, unique = set(), []
    for item in items:
        doi = (item.get("DOI") or "").lower()
        if doi and doi in seen:
            continue
        if doi:
            seen.add(doi)
        unique.append(item)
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
        "unique_dois": len(seen),
        "research": len(research),
        "excluded": excluded,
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


def crossref_fetch(url: str) -> dict:
    request = urllib.request.Request(url, headers={"User-Agent": "research-submission/title_census"})
    for attempt in range(4):
        try:
            with urllib.request.urlopen(request, timeout=60) as response:
                return json.loads(response.read().decode("utf-8"))
        except urllib.error.HTTPError as error:
            if error.code not in (429, 500, 502, 503, 504) or attempt == 3:
                raise
            time.sleep(5 * (attempt + 1))
        except urllib.error.URLError:
            if attempt == 3:
                raise
            time.sleep(5 * (attempt + 1))
    raise RuntimeError("unreachable")


def cache_root() -> Path:
    return Path(os.environ.get("RESEARCH_SUBMISSION_CACHE") or Path.home() / ".cache" / "research-submission")


def fetch_items(issn: str, cache_root: Path, refresh: bool, max_pages: int, fetch=crossref_fetch) -> list:
    """Every journal-article item of an ISSN, from the cache or from Crossref."""
    if not ISSN_RE.match(issn):
        raise ValueError(f"ISSN '{issn}' does not have the form 0000-0000")
    folder = cache_root / "title-census" / issn
    cached = sorted(folder.glob("page-*.json")) if folder.is_dir() else []
    if cached and not refresh:
        return load_items(cached)
    folder.mkdir(parents=True, exist_ok=True)
    for old in cached:
        old.unlink()
    params = {"filter": "type:journal-article", "rows": "1000",
              "select": "DOI,title,published,published-print,published-online,issued,type"}
    mailto = os.environ.get("CROSSREF_MAILTO")
    if mailto:
        params["mailto"] = mailto
    cursor, items = "*", []
    for page in range(1, max_pages + 1):
        url = f"{API}/journals/{issn}/works?" + urllib.parse.urlencode({**params, "cursor": cursor})
        data = fetch(url)
        page_items = items_of(data)
        (folder / f"page-{page:03d}.json").write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
        items.extend(page_items)
        cursor = (data.get("message") or {}).get("next-cursor") if isinstance(data, dict) else None
        if not page_items or not cursor or not CURSOR_RE.match(cursor):
            return items
        time.sleep(PAUSE_SECONDS)
    print(f"⚠ stopped after {max_pages} pages ({len(items)} items): the census is incomplete; "
          f"raise --max-pages to read the rest", file=sys.stderr)
    return items


def text_report(report: dict) -> str:
    lines = [f"items read: {report['items']}  distinct DOIs: {report['unique_dois']}  research titles: {report['research']}"]
    if report["excluded"]:
        lines.append("excluded: " + ", ".join(f"{k} {v}" for k, v in sorted(report["excluded"].items())))
    w = report["words"]
    lines.append(f"words per title: median {w['median']} (quartiles {w['q1']}–{w['q3']})")
    lines.append("forms (a title may have several):")
    for form, entry in report["forms"].items():
        lines.append(f"  {form:14} {entry['count']:6}  {entry['share']:5.1f}%")
        for example in entry["examples"]:
            lines.append(f"      e.g. {example}")
    if "like" in report:
        like = report["like"]
        lines.append(f"titles containing {', '.join(like['words'])}: {like['found']} (newest first)")
        lines.extend(f"  - {t}" for t in like["titles"])
    return "\n".join(lines)


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description="Measure how a journal writes its titles.")
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--issn")
    source.add_argument("--from-file", action="append", dest="files")
    parser.add_argument("--like", action="append", default=[])
    parser.add_argument("--examples", type=int, default=10)
    parser.add_argument("--max-pages", type=int, default=50)
    parser.add_argument("--refresh", action="store_true")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args(argv)
    try:
        if args.issn is not None:
            if not ISSN_RE.match(args.issn):
                print(f"ISSN '{args.issn}' does not have the form 0000-0000 (digits, last may be X)", file=sys.stderr)
                return 2
            items = fetch_items(args.issn, cache_root(), args.refresh, args.max_pages)
        else:
            items = load_items(args.files)
    except (OSError, ValueError, urllib.error.URLError) as error:
        print(f"title_census: {error}", file=sys.stderr)
        return 1
    report = census(items, like=args.like, examples=args.examples)
    print(json.dumps(report, ensure_ascii=False, indent=1) if args.json else text_report(report))
    return 0


if __name__ == "__main__":
    sys.exit(main())
