#!/usr/bin/env bash
# keep-source.sh — choose the file that is safe to store under sources/
#
# Usage:
#   bash keep-source.sh <original> <converted-md-or-empty> <dest-dir> <redacted:0|1>
#
# When a converted source was redacted, store only the redacted markdown and
# leave the original binary out of dest-dir. Otherwise copy the original.
#
# Prints the path of the file written into dest-dir.

set -u

ORIGINAL="${1:?Usage: $0 <original> <converted-md-or--> <dest-dir> <redacted:0|1>}"
CONVERTED="${2:?}"
DEST="${3:?}"
REDACTED="${4:?}"

mkdir -p "$DEST"

if [ "$REDACTED" = "1" ] && [ "$CONVERTED" != "-" ] && [ -f "$CONVERTED" ]; then
  target="$DEST/$(basename "$CONVERTED")"
  cp "$CONVERTED" "$target"
  echo "$target"
  exit 0
fi

target="$DEST/$(basename "$ORIGINAL")"
cp "$ORIGINAL" "$target"
echo "$target"
