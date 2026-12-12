#!/usr/bin/env bash
# test_find_missing_pages.sh — fixture tests for find-missing-pages.sh
#
# Fixture: two pages each link to [[existing-page]] (which exists) and
# [[ghost-page]] (which doesn't). Both links are referenced twice, so
# both clear the >=2 references threshold; only ghost-page is MISSING.
# Vault root contains a space (F1 mandatory case) — this script quotes
# "$WIKI" correctly throughout, so this is expected to PASS.

SCRIPT="$SCRIPTS_DIR/find-missing-pages.sh"

base=$(mktemp -d)
wiki="$base/audit vault/wiki"
mkdir -p "$wiki"

cat > "$wiki/page-a.md" <<'EOF'
# Page A

See [[existing-page]] and [[ghost-page]].
EOF

cat > "$wiki/page-b.md" <<'EOF'
# Page B

Also [[existing-page]] and [[ghost-page]] again.
EOF

cat > "$wiki/existing-page.md" <<'EOF'
# Existing Page
EOF

output=$(bash "$SCRIPT" "$wiki")

assert_line_present "MISSING 2 [[ghost-page]]" "$output" \
  "find-missing-pages: flags a link referenced twice with no matching file"

assert_line_absent "[[existing-page]]" "$output" \
  "find-missing-pages: does not flag a link that has a matching file"

assert_line_present "SUMMARY 2 1" "$output" \
  "find-missing-pages: summary counts 2 unique links, 1 missing (vault path contains a space)"

rm -rf "$base"

# Path links resolve by path. A missing path link does not fall back to a
# basename that happens to exist. A bare link matches only a unique basename.
# Names with regex metacharacters such as c++ must match literally.
base=$(mktemp -d)
wiki="$base/audit vault/wiki"
mkdir -p "$wiki/projects/alpha" "$wiki/projects/beta" "$wiki/resources/concepts"

cat > "$wiki/projects/alpha/_overview.md" <<'EOF'
---
type: project
---
# Alpha
EOF

cat > "$wiki/projects/beta/_overview.md" <<'EOF'
---
type: project
---
# Beta
EOF

cat > "$wiki/resources/concepts/shared-name.md" <<'EOF'
---
type: concept
---
# Shared
EOF

cat > "$wiki/projects/alpha/shared-name.md" <<'EOF'
---
type: source
---
# Shared again
EOF

cat > "$wiki/resources/concepts/c++.md" <<'EOF'
---
type: concept
---
# C plus plus
EOF

cat > "$wiki/page-a.md" <<'EOF'
See [[projects/alpha/_overview]], [[c++]], and [[missing/shared-name]].
Also [[once-missing]] and [[shared-name]].
EOF

cat > "$wiki/page-b.md" <<'EOF'
See [[projects/alpha/_overview]], [[c++]], and [[missing/shared-name]] again.
Also [[shared-name]].
EOF

output=$(bash "$SCRIPT" "$wiki")

assert_line_absent "[[projects/alpha/_overview]]" "$output" \
  "find-missing-pages: a path link to an existing overview resolves"

assert_line_absent "[[c++]]" "$output" \
  "find-missing-pages: a unique basename containing regex characters resolves literally"

assert_line_present "MISSING 2 [[missing/shared-name]]" "$output" \
  "find-missing-pages: a missing path link does not fall back to a matching basename"

assert_line_present "MISSING 2 [[shared-name]]" "$output" \
  "find-missing-pages: a bare link is unresolved when the basename is not unique"

assert_line_present "MISSING_ONCE 1 [[once-missing]]" "$output" \
  "find-missing-pages: a singly referenced missing page is reported as MISSING_ONCE"

assert_line_present "SUMMARY 5 2" "$output" \
  "find-missing-pages: MISSING_ONCE lines do not change the missing count"

rm -rf "$base"
