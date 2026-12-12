#!/usr/bin/env bash
# check-index-drift.sh — detect pages missing from indexes, and broken index entries
#
# Usage:
#   bash check-index-drift.sh /path/to/vault/wiki
#   bash check-index-drift.sh /path/to/vault/wiki projects/ai-native-engineering
#
# Arguments:
#   $1  Path to the wiki/ directory (required)
#   $2  Optional: relative path to a project or area folder
#       (e.g. projects/ai-native-engineering or areas/health).
#       When given, checks the scoped INDEX.md + root INDEX.md, and reports
#       NOT_INDEXED only for pages under that folder or whose basename appears
#       in the scoped INDEX.md.
#       When omitted, checks all INDEX.md files against all content pages.
#
# output:
#   NOT_INDEXED <relative_path>        — content file not found in any INDEX.md
#   BROKEN_ENTRY [link] in <index>    — INDEX.md entry with no corresponding file
# Final line:
#   SUMMARY not_indexed_count broken_count

WIKI="${1:?Usage: $0 /path/to/vault/wiki [project/subdir]}"
SCOPE="$2"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=.claude/skills/wiki-lint/scripts/lib.sh
source "$SCRIPT_DIR/lib.sh"

NAV_PATTERN="/(INDEX|QUESTIONS|CHANGELOG)\.md$"
IGNORE_LINK="^(INDEX|QUESTIONS|CHANGELOG|page-name|concept-name|entity-name)$"

tmpout=$(mktemp)
catalog=$(build_page_catalog "$WIKI")

page_is_indexed() {
  local target="$1"
  local idx link resolved
  while IFS= read -r idx; do
    [ -f "$idx" ] || continue
    while IFS= read -r link; do
      [ -n "$link" ] || continue
      resolved=$(resolve_wikilink "$catalog" "$link")
      if [ "$resolved" = "$target" ]; then
        return 0
      fi
    done < <(file_wikilinks "$idx")
  done < <(find "$WIKI" -name "INDEX.md")
  return 1
}

in_project_scope() {
  local relpath="$1"
  local base
  [ -n "$SCOPE" ] || return 0
  case "$relpath" in
    "$SCOPE"/*) return 0 ;;
  esac
  base=$(basename "$relpath" .md)
  if [ "$base" != "_overview" ] && [ -f "$WIKI/$SCOPE/INDEX.md" ] && grep -qE -- "(^|[^A-Za-z0-9_-])${base}([^A-Za-z0-9_-]|$)" "$WIKI/$SCOPE/INDEX.md"; then
    return 0
  fi
  return 1
}

while IFS= read -r page; do
  target="${page#"$WIKI/"}"
  target="${target%.md}"
  relpath="${page#"$WIKI/"}"

  if ! page_is_indexed "$target"; then
    if in_project_scope "$relpath"; then
      echo "NOT_INDEXED $relpath" >> "$tmpout"
    fi
  fi
done < <(
  find "$WIKI" -name "*.md" | grep -vE "$NAV_PATTERN" | sort \
    | while IFS= read -r f; do is_linkable_page "$f" && printf '%s\n' "$f"; done
)

if [ -n "$SCOPE" ]; then
  index_file_list="$WIKI/$SCOPE/INDEX.md
$WIKI/INDEX.md"
else
  index_file_list=$(find "$WIKI" -name "INDEX.md" | sort)
fi

while IFS= read -r indexfile; do
  [ -f "$indexfile" ] || continue
  relindex="${indexfile#"$WIKI/"}"

  while IFS= read -r rawlink; do
    [ -n "$rawlink" ] || continue
    linkname="${rawlink##*/}"
    linkname="${linkname%%#*}"

    if echo "$linkname" | grep -qE "$IGNORE_LINK"; then
      continue
    fi

    found=$(resolve_wikilink "$catalog" "$rawlink")
    if [ -z "$found" ]; then
      echo "BROKEN_ENTRY [[$rawlink]] in $relindex" >> "$tmpout"
    fi
  done < <(file_wikilinks "$indexfile")
done <<< "$index_file_list"

cat "$tmpout"

not_indexed=$(grep -c "^NOT_INDEXED" "$tmpout" || true)
broken=$(grep -c "^BROKEN_ENTRY" "$tmpout" || true)
rm -f "$tmpout"

echo "SUMMARY $not_indexed $broken"
