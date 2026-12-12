#!/usr/bin/env bash
# already-ingested.sh — decide whether an inbox file is already in the wiki
#
# Usage:
#   bash already-ingested.sh <inbox-file> <wiki-dir>
#
# Compares basename and content checksum against files under wiki/**/sources/.
# A matching name with different content is a collision, not a completed ingest.
#
# output:
#   NEW
#   SAME <relative-or-absolute-path>
#   DIFF <relative-or-absolute-path>

set -u

SRC="${1:?Usage: $0 <inbox-file> <wiki-dir>}"
WIKI="${2:?Usage: $0 <inbox-file> <wiki-dir>}"

if [ ! -f "$SRC" ]; then
  echo "already-ingested: $SRC: no such file" >&2
  exit 1
fi

base=$(basename "$SRC")
src_sum=$(cksum < "$SRC" | awk '{print $1 " " $2}')

matches=0
while IFS= read -r candidate; do
  [ -f "$candidate" ] || continue
  matches=$((matches + 1))
  cand_sum=$(cksum < "$candidate" | awk '{print $1 " " $2}')
  if [ "$cand_sum" = "$src_sum" ]; then
    echo "SAME $candidate"
  else
    echo "DIFF $candidate"
  fi
done < <(find "$WIKI" -type f -name "$base" -path "*/sources/*" | sort)

if [ "$matches" -eq 0 ]; then
  echo "NEW"
fi

exit 0
