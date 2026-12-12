#!/usr/bin/env bash
# find-orphans.sh — find wiki pages with fewer than 2 inbound wikilinks
#
# Usage:
#   bash find-orphans.sh /path/to/vault/wiki
#
# Always runs across the full wiki (inbound links must be checked globally).
# Project scoping is done by the lint skill: run globally, filter results to
# pages listed in the project INDEX.md.
#
# output (one line per orphan):
#   ORPHAN <inbound_count> <relative_path>
# Final line:
#   SUMMARY pages_checked orphan_count

WIKI="${1:?Usage: $0 /path/to/vault/wiki}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=.claude/skills/wiki-lint/scripts/lib.sh
source "$SCRIPT_DIR/lib.sh"

NAV_PATTERN="/(INDEX|QUESTIONS|CHANGELOG)\.md$"

tmpout=$(mktemp)
total=0
catalog=$(build_page_catalog "$WIKI")

while IFS= read -r page; do
  total=$((total + 1))
  target="${page#"$WIKI/"}"
  target="${target%.md}"

  inbound=0
  while IFS= read -r other; do
    [ "$other" = "$page" ] && continue
    case "$(page_type "$other")" in
      output|query|thinking-log) continue ;;
    esac
    hit=0
    while IFS= read -r link; do
      [ -n "$link" ] || continue
      resolved=$(resolve_wikilink "$catalog" "$link")
      if [ "$resolved" = "$target" ]; then
        hit=1
        break
      fi
    done < <(file_wikilinks "$other")
    [ "$hit" -eq 1 ] && inbound=$((inbound + 1))
  done < <(find "$WIKI" -name "*.md")

  if [ "$inbound" -lt 2 ]; then
    relpath="${page#"$WIKI/"}"
    echo "ORPHAN $inbound $relpath" >> "$tmpout"
  fi

done < <(
  find "$WIKI" -name "*.md" | grep -vE "$NAV_PATTERN" | sort \
    | while IFS= read -r f; do is_linkable_page "$f" && printf '%s\n' "$f"; done
)

cat "$tmpout"
orphan_count=$(wc -l < "$tmpout" | tr -d ' ')
rm -f "$tmpout"

echo "SUMMARY $total $orphan_count"
