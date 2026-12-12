#!/usr/bin/env bash
# find-archive-candidates.sh — list pages that look ready to archive
#
# Usage:
#   bash find-archive-candidates.sh /path/to/vault
#
# Projects with status complete are candidates.
# Resource and area pages with status active or stub, age >= 90 days, and
# zero inbound links are candidates. A page is referenced when another
# markdown file links to it, or when CHANGELOG.md mentions its basename.
#
# output:
#   ARCHIVE_CANDIDATE <reason> <relative_path>
# Final line:
#   SUMMARY pages_checked candidate_count

VAULT="${1:?Usage: $0 /path/to/vault}"
WIKI="$VAULT/wiki"
CHANGELOG="$VAULT/CHANGELOG.md"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=.claude/skills/wiki-lint/scripts/lib.sh
source "$SCRIPT_DIR/lib.sh"

tmpout=$(mktemp)
checked=0
candidates=0
today=$(date +%s)
catalog=""
[ -d "$WIKI" ] && catalog=$(build_page_catalog "$WIKI")

page_field() {
  local file="$1" field="$2"
  awk -v field="$field" '
    NR==1 { if ($0 != "---") exit; next }
    /^---$/ { exit }
    $0 ~ "^" field ":" {
      sub("^" field ":[[:space:]]*", "")
      sub("[[:space:]]*$", "")
      print
      exit
    }
  ' "$file"
}

inbound_count() {
  local page="$1" target other link resolved count=0
  target="${page#"$WIKI/"}"
  target="${target%.md}"
  while IFS= read -r other; do
    [ "$other" = "$page" ] && continue
    while IFS= read -r link; do
      [ -n "$link" ] || continue
      resolved=$(resolve_wikilink "$catalog" "$link")
      if [ "$resolved" = "$target" ]; then
        count=$((count + 1))
        break
      fi
    done < <(file_wikilinks "$other")
  done < <(find "$WIKI" -name "*.md")
  printf '%s\n' "$count"
}

changelog_mentions() {
  local base="$1"
  [ -f "$CHANGELOG" ] || return 1
  grep -qF -- "$base" "$CHANGELOG"
}

age_days() {
  local stamp="$1" ts
  [ -n "$stamp" ] || { printf '%s\n' 0; return; }
  ts=$(date -d "$stamp" +%s 2>/dev/null || date -j -f "%Y-%m-%d" "$stamp" +%s 2>/dev/null || true)
  [ -n "$ts" ] || { printf '%s\n' 0; return; }
  printf '%s\n' $(( (today - ts) / 86400 ))
}

if [ -d "$WIKI" ]; then
  while IFS= read -r page; do
    is_content_page "$page" || continue
    checked=$((checked + 1))
    relpath="${page#"$WIKI/"}"
    type=$(page_type "$page")
    status=$(page_field "$page" status)
    base=$(basename "$page" .md)

    if [ "$type" = "project" ] && [ "$status" = "complete" ]; then
      echo "ARCHIVE_CANDIDATE complete $relpath" >> "$tmpout"
      candidates=$((candidates + 1))
      continue
    fi

    case "$relpath" in
      resources/*|areas/*) ;;
      *) continue ;;
    esac
    case "$status" in
      active|stub) ;;
      *) continue ;;
    esac

    stamp=$(page_field "$page" updated)
    [ -n "$stamp" ] || stamp=$(page_field "$page" created)
    days=$(age_days "$stamp")
    [ "$days" -ge 90 ] || continue

    links=$(inbound_count "$page")
    [ "$links" -eq 0 ] || continue
    if changelog_mentions "$base"; then
      continue
    fi

    echo "ARCHIVE_CANDIDATE unreferenced $relpath" >> "$tmpout"
    candidates=$((candidates + 1))
  done < <(find "$WIKI" -name "*.md" | sort)
fi

cat "$tmpout"
rm -f "$tmpout"
echo "SUMMARY $checked $candidates"
