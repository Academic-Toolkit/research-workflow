#!/usr/bin/env bash
# Convert every PDF and DOCX under references/<category>/ to Markdown with marker.
#
# Reads:  references/<category>/*.pdf, *.docx   (every folder, or link to a folder, in references/
#                                                 except md and names starting with "."; links to
#                                                 files are followed; subfolders are not read)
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

# The extensions marker reads (SUPPORTED_FILE_EXTENSIONS in marker/scripts/convert.py). Two of them
# with one stem go to one output folder; a .bib or .txt beside a PDF does not.
MARKER_EXT='pdf|docx|pptx|xlsx|epub|html|htm|png|jpg|jpeg|gif|webp|tif|tiff|bmp'

lower() { printf '%s\n' "$1" | LC_ALL=C tr 'A-Z' 'a-z'; }

categories=()
while IFS= read -r dir; do
  categories+=("$(basename "$dir")")
done < <(find -L references -mindepth 1 -maxdepth 1 -type d ! -name md ! -name '.*' | LC_ALL=C sort)

# Inputs: PDF and DOCX files, or links to them, directly in a category. find -L follows links.
inputs=()
for cat in ${categories[@]+"${categories[@]}"}; do
  while IFS= read -r f; do
    inputs+=("$f")
  done < <(find -L "references/$cat" -mindepth 1 -maxdepth 1 -type f ! -name '.*' \( -iname '*.pdf' -o -iname '*.docx' \) | LC_ALL=C sort)
done

# Files marker will not read are named, never skipped in silence: loose files in references/, and
# files in a subfolder of a category (marker reads only the top level of the folder it is given).
while IFS= read -r f; do
  echo "convert_references: not in a category folder, not converted: ${f#references/}" >&2
done < <(find -L references -mindepth 1 -maxdepth 1 -type f ! -name '.*' | LC_ALL=C sort)
# -H follows the category itself when it is a link, and no link below it: a link inside a category is
# named, not walked, so a link to a large or distant tree is not searched.
for cat in ${categories[@]+"${categories[@]}"}; do
  while IFS= read -r f; do
    echo "convert_references: in a subfolder, not converted: ${f#references/}" >&2
  done < <(find -H "references/$cat" -mindepth 2 \( -type f -o -type l \) ! -path '*/.*' | LC_ALL=C sort)
  while IFS= read -r f; do
    echo "convert_references: a link to a folder, not converted: ${f#references/}" >&2
  done < <(find -H "references/$cat" -mindepth 1 -maxdepth 1 -type l ! -name '.*' -exec test -d {} \; -print | LC_ALL=C sort)
done

# The texts and their conversions are copyrighted: warn about every path git would pick up.
# git refuses (status 128) a path beyond a symbolic link, such as a file in a linked category: then
# the link itself, or the folder holding it, is what git would pick up, so that path is checked.
ignored_by_git() {
  local p="$1" rc
  while :; do
    rc=0
    git check-ignore -q -- "$p" 2>/dev/null || rc=$?
    [ "$rc" -le 1 ] && return "$rc"
    p="${p%/}"; case "$p" in */*) p="${p%/*}" ;; *) return 1 ;; esac
  done
}
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  not_ignored=()
  for path in references/md/ ${inputs[@]+"${inputs[@]}"}; do
    ignored_by_git "$path" || not_ignored+=("${path%/}")
  done
  if [ "${#not_ignored[@]}" -gt 0 ]; then
    echo "convert_references: warning: git does not ignore these paths; add references/ to .gitignore:" >&2
    printf '  %s\n' "${not_ignored[@]}" >&2
  fi
fi

# DOCX goes through WeasyPrint, which does not find Homebrew's glib on macOS without this
# ("cannot load library 'libgobject-2.0-0'"). Setting the variable replaces dyld's default fallback,
# so when it was unset the default (/usr/local/lib:/usr/lib) is kept after Homebrew's lib.
if command -v brew >/dev/null && prefix=$(brew --prefix 2>/dev/null) && [ -n "$prefix" ]; then
  export DYLD_FALLBACK_LIBRARY_PATH="$prefix/lib:${DYLD_FALLBACK_LIBRARY_PATH:-/usr/local/lib:/usr/lib}"
fi

out=references/md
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
conflicts=0
for cat in ${categories[@]+"${categories[@]}"}; do
  # Stems shared by two files marker reads, compared without case: a macOS volume does not tell
  # Jones/ from jones/, so marker writes both to one folder and the second overwrites the first.
  shared=$(find -L "references/$cat" -mindepth 1 -maxdepth 1 -type f ! -name '.*' -exec basename {} \; \
           | { LC_ALL=C grep -iE "\.(${MARKER_EXT})\$" || true; } \
           | LC_ALL=C sed 's/\.[^.]*$//' | LC_ALL=C tr 'A-Z' 'a-z' | LC_ALL=C sort | LC_ALL=C uniq -d)
  for f in ${inputs[@]+"${inputs[@]}"}; do
    [ "$(dirname "$f")" = "references/$cat" ] || continue
    name=$(basename "$f")
    stem="${name%.*}"
    md="$out/$cat/$stem/$stem.md"
    if [ -n "$shared" ] && printf '%s\n' "$shared" | LC_ALL=C grep -Fxq -- "$(lower "$stem")"; then
      printf '%s\t%s\tCONFLICT\t0\t0\n' "$cat" "$name" >> "$report"
      problems+=("$cat/$name: CONFLICT")
      conflicts=$((conflicts + 1))
    elif [ -s "$md" ]; then
      bytes=$(wc -c < "$md" | tr -d ' ')
      rows=$(grep -c '^|' "$md" || true)
      printf '%s\t%s\tok\t%s\t%s\n' "$cat" "$name" "$bytes" "$rows" >> "$report"
    else
      printf '%s\t%s\tMISSING\t0\t0\n' "$cat" "$name" >> "$report"
      problems+=("$cat/$name: MISSING")
    fi
  done
done

total=$(($(wc -l < "$report") - 1))
echo "converted $((total - ${#problems[@]})) / $total; report: $report"
if [ "${#problems[@]}" -gt 0 ]; then
  echo "${#problems[@]} file(s) have no .md of their own:" >&2
  printf '  %s\n' "${problems[@]}" >&2
  if [ "$conflicts" -gt 0 ]; then
    echo "a CONFLICT: rename one of the files, delete references/md/<category>/<stem>/, run again" >&2
  fi
fi
if [ "${#failed[@]}" -gt 0 ]; then
  echo "marker failed for: ${failed[*]}" >&2
  exit 3
fi
[ "${#problems[@]}" -eq 0 ] || exit 2
