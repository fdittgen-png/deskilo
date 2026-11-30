#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# #4552 -- does a project's migration ledger agree with the files of supabase/migrations? It reads
# supabase_migrations.schema_migrations of <project-ref> with the developer's own Supabase login (no CI secret) and
# compares each recorded entry with the file of its name: tool/migration_drift.dart. One line when every entry agrees;
# otherwise each file that does not, the first statement that differs and the routines it defines.
#
#   scripts/migration_drift.sh <project-ref>
#
# Exit 0 when the ledger agrees, 1 when it does not, 64 on a usage error, 2 when the ledger cannot be read.
set -euo pipefail

ref="${1:-}"
if [[ ! "$ref" =~ ^[a-z0-9]{20}$ ]]; then
  echo "usage: scripts/migration_drift.sh <project-ref>" >&2
  exit 64
fi
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
ledger="$(mktemp -t migration_ledger.XXXXXX)"
trap 'rm -f "$ledger"' EXIT
if ! supabase db query --linked --project-ref "$ref" "$(dart run tool/migration_drift.dart sql)" >"$ledger" 2>/dev/null; then
  echo "the ledger of $ref could not be read (supabase login, network or rights)" >&2
  exit 2
fi
dart run tool/migration_drift.dart check "$ledger"
