#!/usr/bin/env bash
# run.sh — run all wiki-lint script fixture tests
#
# Usage:
#   bash .claude/skills/wiki-lint/tests/run.sh
#
# Space-containing vault paths are covered by the fixture tests and are
# expected to pass. LC_ALL=C keeps path ordering stable across locales.

set -u
export LC_ALL=C

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPTS_DIR="$(cd "$TESTS_DIR/../scripts" && pwd)"

# shellcheck source=helpers.sh
source "$TESTS_DIR/helpers.sh"

for test_file in "$TESTS_DIR"/test_*.sh; do
  echo "--- $(basename "$test_file") ---"
  source "$test_file"
done

print_summary
exit $?
