#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# psql on a copy of the database that nothing else uses meanwhile: what `pg_prove --psql-bin` starts for each file
# (scripts/pgtap_run.sh). The copy named last wins over an address given before it.
. "$(dirname "${BASH_SOURCE[0]}")/db_copies.sh"
copies_take
exec psql "$@" -d "$COPY_URL"
