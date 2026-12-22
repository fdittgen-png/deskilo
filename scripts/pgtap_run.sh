#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# The pgTAP suite against the job's replayed database, as `supabase test db`
# runs it (pg_prove over supabase/tests/database, pgTAP created in the
# `extensions` schema for the run and dropped after it when the run created
# it), but in two batches:
#
#   parallel  pg_prove -j "$PGTAP_JOBS" over every file that holds nothing
#             another file can wait on;
#   serial    one file at a time, after the parallel batch, for every file
#             that takes a lock on a shared object or shares a fixture key.
#
# Every file is one transaction that rolls back
# (test/lint/local_stack_harness_test.dart), so a file never sees another's
# rows or catalogue changes. What two concurrent transactions CAN do is wait
# on each other: DDL, a trigger toggled or a grant on a shared table or
# function, an advisory lock, a sleep or a timeout, a sequence (taken from, or
# only read: another file moves it, and no rollback moves it back), and the same
# literal key (a fixed uuid, an e-mail) inserted by two files. Two such
# waits in opposite order are a deadlock, which Postgres resolves by failing
# one file. So a file with any of those runs in the serial batch; the rule
# is read from the files on every run, and a new file that needs it lands
# there without anyone listing it.
#
# PGTAP_JOBS=1 runs every file serially in one batch (the nightly does, so a
# file that leaks state into another still shows).
#
#   scripts/pgtap_run.sh <db-url>
#   scripts/pgtap_run.sh --list     the two batches, one `batch file` per line
#
# Exit 1 when either batch fails. The output is pg_prove's, so
# tool/mcp_coverage.dart reads it as it read `supabase test db`'s.
set -uo pipefail

DB_URL=${1:?usage: scripts/pgtap_run.sh <db-url> | --list}
JOBS=${PGTAP_JOBS:-4}
DIR=supabase/tests/database

shopt -s nullglob
files=("$DIR"/*.sql)
[ ${#files[@]} -gt 0 ] || { echo "::error::$DIR holds no pgTAP file"; exit 1; }

# A file waits on another, or makes one wait, when it holds any of these
# (comment lines ignored, case-insensitive).
LOCKS='\b(alter[[:space:]]+(table|function|view|type|policy|sequence|role)|drop[[:space:]]+(table|function|policy|trigger|index|view|type|schema|extension|sequence|role)|create[[:space:]]+(or[[:space:]]+replace[[:space:]]+)?(function|procedure|view|trigger|policy|role)[[:space:]]+public\.|create[[:space:]]+(table|index|unique[[:space:]]+index)[[:space:]]+(if[[:space:]]+not[[:space:]]+exists[[:space:]]+)?public\.|create[[:space:]]+trigger|truncate[[:space:]]+(table[[:space:]]+)?public\.|disable[[:space:]]+trigger|session_replication_role|pg_sleep|lock_timeout|statement_timeout|advisory|cron\.|nextval|setval|pg_sequences|last_value|lock[[:space:]]+table|(grant|revoke)[[:space:]].*[[:space:]]on[[:space:]]+(function[[:space:]]+|table[[:space:]]+|all[[:space:]]+tables[[:space:]]+in[[:space:]]+schema[[:space:]]+)?(public|storage|auth)\b)'
# Fixture keys: a literal uuid (the nil uuid is a placeholder, never a key)
# and a literal e-mail.
KEYS="'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'|'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+'"
NIL="'00000000-0000-0000-0000-000000000000'"

keys=$(mktemp); serial=$(mktemp)
trap 'rm -f "$keys" "$serial"' EXIT
for f in "${files[@]}"; do
  body=$(grep -vE '^[[:space:]]*--' "$f")
  if grep -qiE "$LOCKS" <<<"$body"; then echo "$f" >> "$serial"; fi
  { grep -oE "$KEYS" <<<"$body" || true; } | tr '[:upper:]' '[:lower:]' | { grep -vxF "$NIL" || true; } \
    | sort -u | sed "s|^|$f |" >> "$keys"
done
# Every file that shares a literal key with another file.
awk '{n[$2]++; f[$2]=f[$2] " " $1} END {for (k in n) if (n[k] > 1) print f[k]}' "$keys" \
  | tr ' ' '\n' | sed '/^$/d' >> "$serial"

parallel=(); sequential=()
for f in "${files[@]}"; do
  if [ "$JOBS" -le 1 ] || grep -qxF "$f" "$serial"; then sequential+=("$f"); else parallel+=("$f"); fi
done

if [ "$DB_URL" = --list ]; then
  for f in ${parallel[@]+"${parallel[@]}"}; do echo "parallel $f"; done
  for f in ${sequential[@]+"${sequential[@]}"}; do echo "serial $f"; done
  exit 0
fi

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

echo "# pgTAP: ${#parallel[@]} files in parallel (-j $JOBS), ${#sequential[@]} serially after them"
rc=0
if [ ${#parallel[@]} -gt 0 ]; then
  pg_prove -d "$DB_URL" -j "$JOBS" "${parallel[@]}" || rc=1
fi
if [ ${#sequential[@]} -gt 0 ]; then
  pg_prove -d "$DB_URL" "${sequential[@]}" || rc=1
fi

if [ "$existed" = 0 ]; then
  psql "$DB_URL" -qX -c 'drop extension if exists pgtap' >/dev/null || rc=1
fi
exit "$rc"
