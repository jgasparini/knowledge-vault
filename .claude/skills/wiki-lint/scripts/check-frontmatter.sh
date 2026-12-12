#!/usr/bin/env bash
# check-frontmatter.sh — validate page frontmatter against meta/CLAUDE.md Section 3
#
# Usage:
#   bash check-frontmatter.sh /path/to/vault/wiki
#
# Scope: only pages whose frontmatter `type:` is one of the seven Section 3 page
# types (source, concept, entity, topic, project, area, person) are validated.
# Pages with no `type:` field (raw sources, web-clip imports with non-schema
# frontmatter) or a `type:` outside this set (e.g. output, query — outputs/
# working docs use an ad-hoc schema, not Section 3) are out of scope and skipped.
#
# Enums and required fields below are a hardcoded mirror of meta/CLAUDE.md
# Section 3. check-enum-drift.sh guards the closed enums against that schema.
# If the schema changes, update this script to match.
#
# output (one line per violation):
#   BAD_FRONTMATTER <field> <value> <relative_path>
#   MISSING_FIELD <field> <relative_path>
# Final line:
#   SUMMARY pages_checked violation_count

WIKI="${1:?Usage: $0 /path/to/vault/wiki}"

PAGE_TYPES=" source concept entity topic project area person "
SOURCE_TYPES=" article paper report book-chapter meeting email letter video dataset "
RELIABILITIES=" primary practitioner secondary speculative "
ENTITY_KINDS=" person company tool model paper research-group standard publication regulation "
RELATIONSHIPS=" colleague stakeholder external vendor peer "
DECAY_RATES=" fast slow stable "

# prepared_content <file> — strip a UTF-8 BOM and leading blank lines.
prepared_content() {
  sed '1s/^\xEF\xBB\xBF//' "$1" | awk '
    BEGIN { skip=1 }
    skip && /^[[:space:]]*$/ { next }
    { skip=0; print }
  '
}

# frontmatter <file> — print the lines of YAML frontmatter (between the first
# two '---' lines), or nothing if the file has no frontmatter block.
frontmatter() {
  prepared_content "$1" | awk '
    NR==1 { if ($0 != "---") exit; next }
    /^---$/ { exit }
    { print }
  '
}

frontmatter_closed() {
  prepared_content "$1" | awk '
    NR==1 { if ($0 != "---") exit 1; next }
    /^---$/ { found=1; exit }
    END { exit(found ? 0 : 1) }
  '
}

tags_report() {
  local fm="$1" relpath="$2" raw items item count=0
  has_field "$fm" tags || return 0
  raw=$(field_value "$fm" tags)
  if printf '%s\n' "$fm" | grep -q '^tags:[[:space:]]*$'; then
    items=$(printf '%s\n' "$fm" | awk '
      /^tags:[[:space:]]*$/ { found=1; next }
      found && /^[[:space:]]*-[[:space:]]/ {
        sub(/^[[:space:]]*-[[:space:]]*/, "")
        gsub(/^["'"'"']|["'"'"']$/, "")
        print
        next
      }
      found { exit }
    ')
  else
    items=$(printf '%s' "$raw" | sed 's/^\[//; s/\]$//' | tr ',' '\n' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//; s/^["'"'"']//; s/["'"'"']$//' | sed '/^$/d')
  fi
  while IFS= read -r item; do
    [ -n "$item" ] || continue
    count=$((count + 1))
    item="${item#\#}"
    if ! [[ "$item" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]]; then
      echo "BAD_FRONTMATTER tags $item $relpath" >> "$tmpout"
    fi
  done <<< "$items"
  if [ "$count" -ne 0 ] && { [ "$count" -lt 3 ] || [ "$count" -gt 6 ]; }; then
    echo "BAD_FRONTMATTER tags $count $relpath" >> "$tmpout"
  fi
}

filename_report() {
  local page="$1" relpath="$2" base stem
  base=$(basename "$page")
  stem="${base%.md}"
  case "$base" in
    INDEX.md|QUESTIONS.md|CHANGELOG.md|_overview.md) return 0 ;;
  esac
  if [[ "$stem" =~ [0-9]{4}(-[0-9]{2}-[0-9]{2})? ]]; then
    echo "BAD_FILENAME $base $relpath" >> "$tmpout"
    return 0
  fi
  if ! [[ "$stem" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]]; then
    echo "BAD_FILENAME $base $relpath" >> "$tmpout"
  fi
}

# field_value <frontmatter> <field> — print the value of a top-level field,
# stripped of surrounding whitespace and quotes.
field_value() {
  printf '%s\n' "$1" | grep -m1 "^${2}:" \
    | sed -E "s/^${2}:[[:space:]]*//; s/[[:space:]]*\$//; s/^[\"']//; s/[\"']\$//"
}

# has_field <frontmatter> <field>
has_field() {
  printf '%s\n' "$1" | grep -q "^${2}:"
}

tmpout=$(mktemp)
checked=0

while IFS= read -r page; do
  relpath="${page#"$WIKI/"}"
  if ! frontmatter_closed "$page"; then
    if prepared_content "$page" | grep -qE '^type:'; then
      checked=$((checked + 1))
      echo "UNPARSED_FRONTMATTER $relpath" >> "$tmpout"
    fi
    continue
  fi

  fm=$(frontmatter "$page")
  [ -z "$fm" ] && continue

  type=$(field_value "$fm" type)

  case "$PAGE_TYPES" in
    *" $type "*) ;;
    *) continue ;;
  esac

  checked=$((checked + 1))

  case "$type" in
    source)  required="status created updated tags source-type reliability origin" ;;
    concept) required="status created updated tags sources" ;;
    entity)  required="entity-kind status created updated tags sources" ;;
    topic)   required="status created updated tags sources" ;;
    project) required="status created updated tags goal deadline stakeholders review-date" ;;
    area)    required="status created updated tags" ;;
    person)  required="status created updated tags organisation role relationship last-contact" ;;
  esac

  for field in $required; do
    has_field "$fm" "$field" || echo "MISSING_FIELD $field $relpath" >> "$tmpout"
  done

  if [ "$type" = "source" ]; then
    if ! has_field "$fm" project && ! has_field "$fm" area; then
      echo "MISSING_FIELD project $relpath" >> "$tmpout"
    fi
  fi

  tags_report "$fm" "$relpath"
  filename_report "$page" "$relpath"

  status=$(field_value "$fm" status)
  case "$type" in
    source)               valid_status=" processed stub " ;;
    concept|entity|topic) valid_status=" stub active evergreen archived " ;;
    project)              valid_status=" active on-hold complete archived " ;;
    area|person)          valid_status=" active archived " ;;
  esac
  if [ -n "$status" ]; then
    case "$valid_status" in
      *" $status "*) ;;
      *) echo "BAD_FRONTMATTER status $status $relpath" >> "$tmpout" ;;
    esac
  fi

  if [ "$type" = "source" ]; then
    source_type=$(field_value "$fm" source-type)
    if [ -n "$source_type" ]; then
      case "$SOURCE_TYPES" in
        *" $source_type "*) ;;
        *) echo "BAD_FRONTMATTER source-type $source_type $relpath" >> "$tmpout" ;;
      esac
    fi

    reliability=$(field_value "$fm" reliability)
    if [ -n "$reliability" ]; then
      case "$RELIABILITIES" in
        *" $reliability "*) ;;
        *) echo "BAD_FRONTMATTER reliability $reliability $relpath" >> "$tmpout" ;;
      esac
    fi
  fi

  if [ "$type" = "entity" ]; then
    entity_kind=$(field_value "$fm" entity-kind)
    if [ -n "$entity_kind" ]; then
      case "$ENTITY_KINDS" in
        *" $entity_kind "*) ;;
        *) echo "BAD_FRONTMATTER entity-kind $entity_kind $relpath" >> "$tmpout" ;;
      esac
    fi
  fi

  if [ "$type" = "person" ]; then
    relationship=$(field_value "$fm" relationship)
    if [ -n "$relationship" ]; then
      case "$RELATIONSHIPS" in
        *" $relationship "*) ;;
        *) echo "BAD_FRONTMATTER relationship $relationship $relpath" >> "$tmpout" ;;
      esac
    fi
  fi

  if [ "$type" = "topic" ]; then
    decay_rate=$(field_value "$fm" decay-rate)
    if [ -n "$decay_rate" ]; then
      case "$DECAY_RATES" in
        *" $decay_rate "*) ;;
        *) echo "BAD_FRONTMATTER decay-rate $decay_rate $relpath" >> "$tmpout" ;;
      esac
    fi
  fi

done < <(find "$WIKI" -name "*.md" | sort)

cat "$tmpout"
violations=$(wc -l < "$tmpout" | tr -d ' ')
rm -f "$tmpout"

echo "SUMMARY $checked $violations"
