#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# The pgTAP suite against the job's replayed database, as `supabase test db`
# runs it (pg_prove over supabase/tests/database, pgTAP created in the
# `extensions` schema for the run and dropped after it when the run created
# it), PGTAP_JOBS files at a time.
#
# Every file is one transaction that rolls back
# (test/lint/local_stack_harness_test.dart), so a file never sees another's
# rows or catalogue changes. What two of them can do in ONE database is wait on
# each other: DDL, a trigger toggled, a grant, an advisory lock, a sequence, the
# same literal key; two such waits in opposite order are a deadlock, and
# Postgres fails one file. So each running file has a copy of the database to
# itself (scripts/lib/db_copies.sh), and no file has to wait for its turn.
#
# PGTAP_JOBS=1 runs the files one after another in the database itself (the
# nightly does, so a file that leaks state into another still shows).
#
# On copies, a file that runs longer than three minutes is named once a minute
# with its query and what it waits for, and stopped after fifteen; the ten
# slowest files stand at the end (scripts/lib/pgtap_watch.sh).
#
#   scripts/pgtap_run.sh <db-url>
#
# Exit 1 when a file fails. The output is pg_prove's, so
# tool/mcp_coverage.dart reads it as it read `supabase test db`'s.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
. scripts/lib/db_copies.sh
. scripts/lib/pgtap_watch.sh

DB_URL=${1:?usage: scripts/pgtap_run.sh <db-url>}
JOBS=${PGTAP_JOBS:-4}
DIR=supabase/tests/database

shopt -s nullglob
files=("$DIR"/*.sql)
[ ${#files[@]} -gt 0 ] || { echo "::error::$DIR holds no pgTAP file"; exit 1; }

if ! command -v pg_prove >/dev/null 2>&1; then
  if [ "${GITHUB_ACTIONS:-}" = true ]; then
    echo "# pgTAP: installing pg_prove"
    { sudo apt-get update -qq \
        && sudo apt-get install -y -qq --no-install-recommends libtap-parser-sourcehandler-pgtap-perl; } >/dev/null 2>&1 \
      || { echo "::error::pg_prove could not be installed"; exit 1; }
  else
    echo "pg_prove is not installed (Debian/Ubuntu: libtap-parser-sourcehandler-pgtap-perl)" >&2
    exit 1
  fi
fi

existed=$(psql "$DB_URL" -qtAX -c "select count(*) from pg_extension where extname = 'pgtap'") \
  || { echo "::error::cannot reach $DB_URL"; exit 1; }
psql "$DB_URL" -qX -v ON_ERROR_STOP=1 -c 'create extension if not exists pgtap with schema extensions' \
  || { echo "::error::pgTAP could not be created"; exit 1; }

echo "# pgTAP: ${#files[@]} files, $JOBS at a time"
rc=0
if [ "$JOBS" -le 1 ]; then
  pg_prove -d "$DB_URL" "${files[@]}" || rc=1
elif copies_make "$DB_URL" "$JOBS"; then
  # The largest first: the one file that takes most of a minute is by far the largest, and started last it would run on
  # alone while the other copies stand idle.
  export PGTAP_TIMES=$COPIES_LOCKS/times
  pgtap_watch & watch=$!
  # shellcheck disable=SC2012,SC2046 # one word per file: no name in the tree has a space
  pg_prove --psql-bin scripts/lib/psql_on_copy.sh -j "$JOBS" $(ls -S "${files[@]}") || rc=1
  kill "$watch"; wait "$watch"
  pgtap_slowest
  copies_drop || rc=1
else
  echo "::error::the copies of the database could not be made"; rc=1
fi

if [ "$existed" = 0 ]; then
  psql "$DB_URL" -qX -c 'drop extension if exists pgtap' >/dev/null || rc=1
fi
exit "$rc"
