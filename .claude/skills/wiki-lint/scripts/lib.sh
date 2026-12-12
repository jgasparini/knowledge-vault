#!/usr/bin/env bash
# lib.sh — shared frontmatter helpers for wiki-lint scripts
#
# Sourced by find-orphans.sh, check-index-drift.sh, and others. Not meant to
# be run directly.

# page_type <file> — print the value of the frontmatter `type:` field, or
# nothing if the file has no frontmatter or no `type:` field.
page_type() {
  awk '
    NR==1 { if ($0 != "---") exit; next }
    /^---$/ { exit }
    /^type:/ {
      sub("^type:[[:space:]]*", "")
      sub("[[:space:]]*$", "")
      sub(/^["'"'"']/, "")
      sub(/["'"'"']$/, "")
      print
      exit
    }
  ' "$1"
}

# is_content_page <file> — true if the file's frontmatter has a `type:` field.
# Raw source files (no frontmatter, or frontmatter without `type:`) are not
# content pages and are excluded here regardless of filename.
is_content_page() {
  [ -n "$(page_type "$1")" ]
}

# is_linkable_page <file> — true if the file is a content page (per
# is_content_page) AND its `type:` is not `output` or `query`. outputs/
# working docs use an ad-hoc schema (see check-frontmatter.sh's scope
# comment) and are not part of the linked wiki structure, so they are
# excluded from orphan and index-drift checks.
is_linkable_page() {
  local type
  type=$(page_type "$1")
  [ -n "$type" ] || return 1
  case "$type" in
    output|query|thinking-log) return 1 ;;
    *) return 0 ;;
  esac
}

# build_page_catalog <wiki> — print each markdown page path relative to wiki,
# without the .md suffix, one per line.
build_page_catalog() {
  local wiki="$1" f rel
  find "$wiki" -name "*.md" | sort | while IFS= read -r f; do
    rel="${f#"$wiki"/}"
    printf '%s\n' "${rel%.md}"
  done
}

# resolve_wikilink <catalog> <rawlink> — print the catalog path a wikilink
# resolves to, or nothing when the link does not uniquely resolve.
# Path links match when the page path equals the link or ends with /link.
# A missing path link does not fall back to the basename.
# Bare links match only when exactly one page has that basename.
resolve_wikilink() {
  local catalog="$1"
  local raw="$2"
  local page base hits=0 hit="" exact="" suffix_count=0 suffix_hit=""

  raw="${raw%%#*}"
  raw="${raw%.md}"
  raw="${raw#"${raw%%[![:space:]]*}"}"
  raw="${raw%"${raw##*[![:space:]]}"}"
  [ -n "$raw" ] || return 0

  if [[ "$raw" == */* ]]; then
    while IFS= read -r page; do
      [ -n "$page" ] || continue
      if [ "$page" = "$raw" ]; then
        exact="$page"
        break
      fi
      case "$page" in
        */"$raw")
          suffix_count=$((suffix_count + 1))
          suffix_hit="$page"
          ;;
      esac
    done <<< "$catalog"
    if [ -n "$exact" ]; then
      printf '%s\n' "$exact"
    elif [ "$suffix_count" -eq 1 ]; then
      printf '%s\n' "$suffix_hit"
    fi
    return 0
  fi

  while IFS= read -r page; do
    [ -n "$page" ] || continue
    base="${page##*/}"
    if [ "$base" = "$raw" ]; then
      hits=$((hits + 1))
      hit="$page"
    fi
  done <<< "$catalog"
  if [ "$hits" -eq 1 ]; then
    printf '%s\n' "$hit"
  fi
}

# file_wikilinks <file> — print each wikilink target, aliases stripped.
file_wikilinks() {
  grep -oE '\[\[[^]]+\]\]' "$1" 2>/dev/null \
    | sed 's/^\[\[//; s/\]\]$//; s/|.*//; s/^[[:space:]]*//; s/[[:space:]]*$//'
}
