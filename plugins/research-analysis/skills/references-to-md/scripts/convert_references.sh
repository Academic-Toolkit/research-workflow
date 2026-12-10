#!/usr/bin/env bash
# Convert every PDF and DOCX under references/<category>/ to Markdown with marker.
#
# Reads:  references/<category>/*.pdf, *.docx   (every folder, or link to a folder, in references/
#                                                 except md and names starting with ".")
# Writes: references/md/<category>/<stem>/<stem>.md   (plus marker's images and meta.json)
#         references/md/_report.tsv                    (one row per input file)
#
# Usage:  bash scripts/convert_references.sh [project-root]   (default: the current directory)
#
# - marker's own models only; add --use_llm by hand when the user asks for LLM assistance.
# - --skip_existing: a rerun converts only what is missing, so an interrupted run can continue.
#   A replaced source keeps its old Markdown until references/md/<category>/<stem>/ is deleted.
# - references/ belongs in .gitignore: the full texts and their conversions stay off the remote.
# - Files a cloud-synced folder keeps online only must be downloaded before this runs.
#
# Exit status: 0 every input has a non-empty .md
#              1 marker is not on PATH, or there is no references/ folder (nothing converted)
#              2 some inputs are MISSING or in CONFLICT (listed on stderr)
#              3 marker failed for some categories (listed on stderr); the report is still written
set -euo pipefail

root="${1:-.}"
cd -- "$root" || { echo "convert_references: cannot enter $root" >&2; exit 1; }
command -v marker >/dev/null || { echo "convert_references: marker not found on PATH (uv tool install 'marker-pdf[full]')" >&2; exit 1; }
[ -d references ] || { echo "convert_references: no references/ folder in $(pwd)" >&2; exit 1; }

# The converted text is copyrighted like the PDFs: warn when git would pick it up.
if git rev-parse --is-inside-work-tree >/dev/null 2>&1 && ! git check-ignore -q references/md/; then
  echo "convert_references: warning: git does not ignore references/md — add references/ to .gitignore" >&2
fi

# DOCX goes through WeasyPrint, which does not find Homebrew's glib on macOS without this
# ("cannot load library 'libgobject-2.0-0'"). Setting the variable replaces dyld's default fallback,
# so when it was unset the default (/usr/local/lib:/usr/lib) is kept after Homebrew's lib.
if command -v brew >/dev/null && prefix=$(brew --prefix 2>/dev/null) && [ -n "$prefix" ]; then
  export DYLD_FALLBACK_LIBRARY_PATH="$prefix/lib:${DYLD_FALLBACK_LIBRARY_PATH:-/usr/local/lib:/usr/lib}"
fi

while IFS= read -r loose; do
  echo "convert_references: not in a category folder, not converted: $(basename "$loose")" >&2
done < <(find references -mindepth 1 -maxdepth 1 -type f ! -name '.*' | LC_ALL=C sort)

out=references/md
categories=()
while IFS= read -r dir; do
  categories+=("$(basename "$dir")")
done < <(find -L references -mindepth 1 -maxdepth 1 -type d ! -name md ! -name '.*' | LC_ALL=C sort)

mkdir -p "$out"
failed=()
for cat in ${categories[@]+"${categories[@]}"}; do
  mkdir -p "$out/$cat"
  echo "== $cat"
  if ! marker "references/$cat" --output_dir "$out/$cat" --output_format markdown --skip_existing; then
    failed+=("$cat")
  fi
done

# Every input must have a non-empty .md of its own; anything else is listed, never skipped silently.
report="$out/_report.tsv"
printf 'category\tfile\tstatus\tbytes\ttable_rows\n' > "$report"
problems=()
for cat in ${categories[@]+"${categories[@]}"}; do
  # marker writes every file with the same stem to one folder, whatever its extension
  shared=$(find "references/$cat/" -maxdepth 1 -type f ! -name '.*' -exec basename {} \; \
           | sed 's/\.[^.]*$//' | LC_ALL=C sort | uniq -d)
  while IFS= read -r f; do
    name=$(basename "$f")
    stem="${name%.*}"
    md="$out/$cat/$stem/$stem.md"
    if [ -n "$shared" ] && printf '%s\n' "$shared" | grep -Fxq -- "$stem"; then
      printf '%s\t%s\tCONFLICT\t0\t0\n' "$cat" "$name" >> "$report"
      problems+=("$cat/$name (CONFLICT: another file has the same name)")
    elif [ -s "$md" ]; then
      bytes=$(wc -c < "$md" | tr -d ' ')
      rows=$(grep -c '^|' "$md" || true)
      printf '%s\t%s\tok\t%s\t%s\n' "$cat" "$name" "$bytes" "$rows" >> "$report"
    else
      printf '%s\t%s\tMISSING\t0\t0\n' "$cat" "$name" >> "$report"
      problems+=("$cat/$name")
    fi
  done < <(find "references/$cat/" -maxdepth 1 -type f ! -name '.*' \( -iname '*.pdf' -o -iname '*.docx' \) | LC_ALL=C sort)
done

total=$(($(wc -l < "$report") - 1))
echo "converted $((total - ${#problems[@]})) / $total; report: $report"
if [ "${#problems[@]}" -gt 0 ]; then
  echo "${#problems[@]} file(s) have no .md of their own:" >&2
  printf '  %s\n' "${problems[@]}" >&2
fi
if [ "${#failed[@]}" -gt 0 ]; then
  echo "marker failed for: ${failed[*]}" >&2
  exit 3
fi
[ "${#problems[@]}" -eq 0 ] || exit 2
