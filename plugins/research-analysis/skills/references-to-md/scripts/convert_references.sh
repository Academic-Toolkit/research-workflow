#!/usr/bin/env bash
# Convert every PDF and DOCX under references/<category>/ to Markdown with marker.
#
# Reads:  references/<category>/*.pdf, *.docx   (every subfolder of references/ except md)
# Writes: references/md/<category>/<stem>/<stem>.md   (plus marker's images and meta.json)
#         references/md/_report.tsv                    (one row per input file)
#
# Usage:  bash scripts/convert_references.sh [project-root]   (default: the current directory)
#
# - marker's own models only; add --use_llm by hand when the user asks for LLM assistance.
# - --skip_existing: a rerun converts only what is missing, so an interrupted run can continue.
# - references/ belongs in .gitignore: the full texts and their conversions stay off the remote.
# - Files a cloud-synced folder keeps online only must be downloaded before this runs.
#
# Exit status: 0 every input has a non-empty .md; 2 some do not (listed on stderr);
#              1 marker is not on PATH, or there is no references/ folder.
set -euo pipefail

root="${1:-.}"
cd "$root" || { echo "convert_references: cannot enter $root" >&2; exit 1; }
command -v marker >/dev/null || { echo "convert_references: marker not found on PATH (uv tool install marker-pdf)" >&2; exit 1; }
[ -d references ] || { echo "convert_references: no references/ folder in $(pwd)" >&2; exit 1; }

# DOCX goes through WeasyPrint, which does not find Homebrew's glib on macOS without this
# ("cannot load library 'libgobject-2.0-0'").
if command -v brew >/dev/null; then
  export DYLD_FALLBACK_LIBRARY_PATH="$(brew --prefix)/lib${DYLD_FALLBACK_LIBRARY_PATH:+:$DYLD_FALLBACK_LIBRARY_PATH}"
fi

out=references/md
categories=()
while IFS= read -r dir; do
  categories+=("$(basename "$dir")")
done < <(find references -mindepth 1 -maxdepth 1 -type d ! -name md ! -name '.*' | LC_ALL=C sort)

mkdir -p "$out"
for cat in ${categories[@]+"${categories[@]}"}; do
  mkdir -p "$out/$cat"
  echo "== $cat"
  marker "references/$cat" --output_dir "$out/$cat" --output_format markdown --skip_existing
done

# Every input must have a non-empty .md; a missing one is listed, never skipped silently.
report="$out/_report.tsv"
printf 'category\tfile\tstatus\tbytes\ttable_rows\n' > "$report"
missing=()
for cat in ${categories[@]+"${categories[@]}"}; do
  while IFS= read -r f; do
    name=$(basename "$f")
    stem="${name%.*}"
    md="$out/$cat/$stem/$stem.md"
    if [ -s "$md" ]; then
      bytes=$(wc -c < "$md" | tr -d ' ')
      rows=$(grep -c '^|' "$md" || true)
      printf '%s\t%s\tok\t%s\t%s\n' "$cat" "$name" "$bytes" "$rows" >> "$report"
    else
      printf '%s\t%s\tMISSING\t0\t0\n' "$cat" "$name" >> "$report"
      missing+=("$cat/$name")
    fi
  done < <(find "references/$cat" -maxdepth 1 -type f ! -name '.*' \( -iname '*.pdf' -o -iname '*.docx' \) | LC_ALL=C sort)
done

total=$(($(wc -l < "$report") - 1))
echo "converted $((total - ${#missing[@]})) / $total; report: $report"
if [ "${#missing[@]}" -gt 0 ]; then
  echo "${#missing[@]} file(s) have no .md:" >&2
  printf '  %s\n' "${missing[@]}" >&2
  exit 2
fi
