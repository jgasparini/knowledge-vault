#!/usr/bin/env bash
# find-missing-pages.sh — find wikilinks that reference non-existent pages
#
# Usage:
#   bash find-missing-pages.sh /path/to/vault/wiki
#
# Always runs across the full wiki. Project scoping is done by the lint skill.
#
# output (one line per missing page with 2+ references):
#   MISSING <ref_count> [[link-name]]
# singly referenced missing pages are reported without changing the summary:
#   MISSING_ONCE <ref_count> [[link-name]]
# Final line:
#   SUMMARY links_checked missing_count

WIKI="${1:?Usage: $0 /path/to/vault/wiki}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=.claude/skills/wiki-lint/scripts/lib.sh
source "$SCRIPT_DIR/lib.sh"

# Wikilinks to always ignore (navigation files, template placeholders)
IGNORE_PATTERN="^(INDEX|QUESTIONS|CHANGELOG|page-name|concept-name|entity-name|source-name|topic-name|link|page|concept|entity)$"

tmplinks=$(mktemp)
tmpout=$(mktemp)
tmponce=$(mktemp)

grep -roh --include="*.md" -E "\[\[[^]]+\]\]" "$WIKI" 2>/dev/null \
  | sed 's/^[^[]*\[\[//; s/\]\]$//' \
  | sed 's/|.*//' \
  | sed 's/^[[:space:]]*//; s/[[:space:]]*$//' \
  | sort | uniq -c | sort -rn > "$tmplinks"

total=$(wc -l < "$tmplinks" | tr -d ' ')
catalog=$(build_page_catalog "$WIKI")

while read -r count rawlink; do
  [ -n "$rawlink" ] || continue
  linkname="${rawlink##*/}"
  linkname="${linkname%%#*}"

  if echo "$linkname" | grep -qE "$IGNORE_PATTERN"; then
    continue
  fi

  found=$(resolve_wikilink "$catalog" "$rawlink")
  if [ -n "$found" ]; then
    continue
  fi

  if [ "$count" -ge 2 ]; then
    echo "MISSING $count [[$rawlink]]" >> "$tmpout"
  elif [ "$count" -eq 1 ]; then
    echo "MISSING_ONCE $count [[$rawlink]]" >> "$tmponce"
  fi
done < "$tmplinks"

cat "$tmpout"
cat "$tmponce"
missing_count=$(wc -l < "$tmpout" | tr -d ' ')
rm -f "$tmplinks" "$tmpout" "$tmponce"

echo "SUMMARY $total $missing_count"
