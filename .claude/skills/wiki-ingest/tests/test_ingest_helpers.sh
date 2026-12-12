#!/usr/bin/env bash
# Fixture tests for already-ingested.sh and keep-source.sh

set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail=0
pass=0

assert_eq() {
  local got="$1" want="$2" msg="$3"
  if [ "$got" = "$want" ]; then
    pass=$((pass + 1))
    echo "  PASS: $msg"
  else
    fail=$((fail + 1))
    echo "  FAIL: $msg"
    echo "    expected: $want"
    echo "    actual:   $got"
  fi
}

base=$(mktemp -d)
wiki="$base/wiki"
mkdir -p "$wiki/projects/demo/sources" "$base/inbox"

printf 'same-bytes' > "$base/inbox/notes.md"
printf 'same-bytes' > "$wiki/projects/demo/sources/notes.md"
out=$(bash "$ROOT/already-ingested.sh" "$base/inbox/notes.md" "$wiki")
assert_eq "$(printf '%s\n' "$out" | awk '{print $1}')" "SAME" "already-ingested: identical content is SAME"

printf 'different-bytes' > "$base/inbox/notes.md"
out=$(bash "$ROOT/already-ingested.sh" "$base/inbox/notes.md" "$wiki")
assert_eq "$(printf '%s\n' "$out" | awk '{print $1}')" "DIFF" "already-ingested: same name with different content is DIFF"

printf 'fresh' > "$base/inbox/other.md"
out=$(bash "$ROOT/already-ingested.sh" "$base/inbox/other.md" "$wiki")
assert_eq "$out" "NEW" "already-ingested: unseen filename is NEW"

printf 'original-secret' > "$base/inbox/report.docx"
printf 'redacted markdown' > "$base/inbox/report.md"
mkdir -p "$base/sources"
kept=$(bash "$ROOT/keep-source.sh" "$base/inbox/report.docx" "$base/inbox/report.md" "$base/sources" 1)
assert_eq "$(basename "$kept")" "report.md" "keep-source: redacted conversion stores the markdown"
assert_eq "$(cat "$kept")" "redacted markdown" "keep-source: stored markdown is the redacted text"
if [ -f "$base/sources/report.docx" ]; then
  fail=$((fail + 1))
  echo "  FAIL: keep-source: redacted conversion must not copy the original binary"
else
  pass=$((pass + 1))
  echo "  PASS: keep-source: redacted conversion must not copy the original binary"
fi

kept=$(bash "$ROOT/keep-source.sh" "$base/inbox/report.docx" "$base/inbox/report.md" "$base/sources-plain" 0)
assert_eq "$(basename "$kept")" "report.docx" "keep-source: unredacted ingest keeps the original"

echo "=== $pass passed, $fail failed ==="
rm -rf "$base"
[ "$fail" -eq 0 ]
