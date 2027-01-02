#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# sql_check.sh [<int-ref>] — lane tool. Parses every migration and
# pgTAP file the branch adds or changes against int, plpgsql bodies included, with the real
# Postgres parser (libpg_query via pglast) and NO database: nothing is executed anywhere.
# Run it in the worktree before a db-preview: a stray parenthesis, a missing end; or a CASE
# inside an IF costs a 15-minute preview, and this finds them in about 2 seconds.
# It cannot find runtime faults (a subquery returning two rows, a wrong expected value):
# the db-preview still decides those.
set -u
INT=${1:-origin/int/v3-r$(git ls-remote origin 'refs/heads/int/v3-r*' | sed 's/.*r//' | sort -n | tail -1)}
git fetch -q origin "${INT#origin/}" 2>/dev/null
mb=$(git merge-base HEAD "$INT") || { echo "sql_check: no merge base with $INT" >&2; exit 2; }
# Committed and uncommitted changes both count: the check is for before the push too.
files=$( { git diff --name-only --diff-filter=AMR "$mb" HEAD; git diff --name-only --diff-filter=AMR HEAD; } \
  | grep -E '^supabase/(migrations|tests/database)/.*\.sql$' | sort -u | while read -r f; do [ -f "$f" ] && echo "$f"; done)
[ -n "$files" ] || { echo "sql_check: no migration or pgTAP file touched"; exit 0; }
"$HOME/.claude/lane-tools/sqlparse-venv/bin/python" -I "$HOME/.claude/lane-tools/sql_parse_check.py" $files \
  && echo "sql_check: $(echo "$files" | wc -l | tr -d ' ') file(s) parse"
status=$?
# A patch that looks for several lines of a function from the first months is green in CI and refused by the hosted
# database, which wraps those functions differently (1277, 22 Dec). A finding counts like a parse error: no preview.
anchored=$(echo "$files" | grep '^supabase/migrations/')
if [ -n "$anchored" ]; then
  python3 -I "$HOME/.claude/lane-tools/anchor_check.py" $anchored && echo "sql_check: no patch depends on the line breaks of an old function" || status=1
fi
# The real database runs all migrations in one session: a helper of the same name as an earlier one needs 'or replace' (1608, 2 Jan).
[ -z "$anchored" ] || ! grep -nEi '^[[:space:]]*create[[:space:]]+function[[:space:]]+pg_temp\.' $anchored /dev/null || { echo "sql_check: write 'create or replace function pg_temp...' there"; status=1; }
# A pgTAP file that leaves a guard of posted documents switched off makes a check red that only the merge run knows (25 Dec).
tests=$(echo "$files" | grep '^supabase/tests/database/')
if [ -n "$tests" ]; then
  python3 -I "$HOME/.claude/lane-tools/posted_guard_check.py" $tests || status=1
fi
# Snapshots, contract digests and migrations must agree before a READY and after every renumbering (21 Dec). Before the
# first db-preview the snapshots do not exist yet, so a finding is shown and does not change this script's exit code.
snap=$(python3 -I "$HOME/.claude/lane-tools/snapshot_check.py" $(echo "$files" | grep '^supabase/migrations/') 2>&1) \
  && echo "sql_check: snapshots, contract digests and migrations agree" \
  || printf 'sql_check: NOT READY YET, fix before a READY (normal before the first db-preview):\n%s\n' "$snap"
exit $status
