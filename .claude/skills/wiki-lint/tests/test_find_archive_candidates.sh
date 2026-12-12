#!/usr/bin/env bash
# test_find_archive_candidates.sh — fixture tests for find-archive-candidates.sh

SCRIPT="$SCRIPTS_DIR/find-archive-candidates.sh"

base=$(mktemp -d)
vault="$base/audit vault"
wiki="$vault/wiki"
mkdir -p "$wiki/projects/done" "$wiki/resources/concepts"

cat > "$vault/CHANGELOG.md" <<'EOF'
# Changelog
Mentioned mentioned-page during an earlier ingest.
EOF

cat > "$wiki/projects/done/_overview.md" <<'EOF'
---
type: project
status: complete
created: 2026-01-01
updated: 2026-01-01
---
# Done
EOF

cat > "$wiki/resources/concepts/old-unreferenced.md" <<'EOF'
---
type: concept
status: active
created: 2025-01-01
updated: 2025-01-01
---
# Old
EOF

cat > "$wiki/resources/concepts/mentioned-page.md" <<'EOF'
---
type: concept
status: stub
created: 2025-01-01
updated: 2025-01-01
---
# Mentioned
EOF

cat > "$wiki/resources/concepts/recent-page.md" <<'EOF'
---
type: concept
status: active
created: 2026-12-01
updated: 2026-12-01
---
# Recent
EOF

output=$(bash "$SCRIPT" "$vault")

assert_line_present "ARCHIVE_CANDIDATE complete projects/done/_overview.md" "$output" \
  "find-archive-candidates: flags a project whose status is complete"

assert_line_present "ARCHIVE_CANDIDATE unreferenced resources/concepts/old-unreferenced.md" "$output" \
  "find-archive-candidates: flags an old unreferenced resource page"

assert_line_absent "mentioned-page.md" "$output" \
  "find-archive-candidates: a changelog mention counts as a reference"

assert_line_absent "recent-page.md" "$output" \
  "find-archive-candidates: a recently updated page is not an archive candidate"

assert_line_present "SUMMARY 4 2" "$output" \
  "find-archive-candidates: summary counts checked pages and candidates"

rm -rf "$base"
