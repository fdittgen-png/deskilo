#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# psql on a copy of the database that nothing else uses meanwhile: what `pg_prove --psql-bin` starts for each file
# (scripts/pgtap_run.sh). The copy named last wins over an address given before it. The session bears the name of the
# file, and how long the file took goes to PGTAP_TIMES when that is set.
. "$(dirname "${BASH_SOURCE[0]}")/db_copies.sh"
file=
for word in "$@"; do case "$word" in *.sql) file=${word##*/} ;; esac; done
copies_take
export PGAPPNAME="pgtap:$file"
SECONDS=0
psql "$@" -d "$COPY_URL"
code=$?
[ -z "${PGTAP_TIMES:-}" ] || echo "$SECONDS $file" >> "$PGTAP_TIMES"
exit "$code"
