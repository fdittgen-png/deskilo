#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# #4397 -- a lane's migration that creates, restates or drops a function updates its file under supabase/schema/functions/
# in the same branch, or the database job's comparison fails. This predicts those files on the dev project in ONE
# rolled-back transaction: the migrations given (in order: every one not yet on dev), then pg_get_functiondef of each
# function they name, smuggled out in the aborting RAISE. Nothing is applied.
#
#   tool/function_snapshot_predict.sh [--also name,name] [supabase/migrations/NNNN_x.sql ...]
#
# Every repository migration above dev's schema version is applied first, in order, and named (a lane need not know
# what dev lacks); the files given are added after them unless they are among them. Dev at a version whose file is not
# in this branch is refused: the branch is behind dev (merge the int branch), and a prediction would mix in changes it
# does not have. Without supabase/schema/functions/ the branch predates the snapshot: merge the int branch first.
#
# The names are every `create [or replace] function public.<name>` and `drop function [if exists] public.<name>` of the
# files, and every function they patch by anchor (`pg_get_functiondef('public.<name>...`, `proname = '<name>'`) or
# change with `alter function public.<name>`; --also adds one changed any other way. A name with no
# function left after the migrations loses its file. A body restated whole equals the replay's byte for byte; one
# patched by anchor is dev's long-patched text and may differ: the database job's diff is then the proof, and its
# report/functions/<name>.sql is the file to commit.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
project=${DESKILO_DEV_PROJECT:-zwzbynivewivvjmripeb}
also=''
if [[ "${1:-}" == --also ]]; then also=${2:?--also needs names}; shift 2; fi
for f in "$@"; do [[ -f "$f" ]] || { echo "function_snapshot_predict: no file $f" >&2; exit 66; }; done
[[ -d "$here/supabase/schema/functions" && -f "$here/scripts/function_snapshot.py" ]] || {
  echo "function_snapshot_predict: this branch has no supabase/schema/functions/ (it predates the snapshot): merge the int branch first" >&2
  exit 69
}

# what dev lacks: every repository migration above its schema version, in order
dev_version=$(supabase db query --linked --project-ref "$project" -o json "select version from public.deskilo_schema_version" 2>/dev/null \
  | python3 -I -c 'import json,sys; d=json.load(sys.stdin); rows=d if isinstance(d,list) else d.get("rows",[]); print(rows[0]["version"] if rows else "")' 2>/dev/null || true)
[[ "$dev_version" =~ ^[0-9]+$ ]] || { echo "function_snapshot_predict: could not read dev's schema version" >&2; exit 69; }
if ! compgen -G "$here/supabase/migrations/$(printf '%04d' "$dev_version")_*.sql" >/dev/null; then
  echo "function_snapshot_predict: dev is at $dev_version, and this branch has no migration $dev_version: it is behind dev; merge the int branch first" >&2
  exit 65
fi
pending=()
for f in "$here"/supabase/migrations/[0-9]*_*.sql; do
  n=$(basename "$f"); n=${n%%_*}
  ((10#$n > dev_version)) && pending+=("supabase/migrations/$(basename "$f")")
done
given=()
for f in "$@"; do
  rel=supabase/migrations/$(basename "$f")
  [[ " ${pending[*]-} " == *" $rel "* ]] || given+=("$f")
done
set -- ${pending[@]+"${pending[@]}"} ${given[@]+"${given[@]}"}
(($# > 0)) || { echo "function_snapshot_predict: dev is at $dev_version and nothing in this branch is above it; name a migration" >&2; exit 64; }
echo "function_snapshot_predict: dev is at $dev_version; applying in order: $*"
cd "$here"

names=$( { grep -hoiE '(create[[:space:]]+(or[[:space:]]+replace[[:space:]]+)?function|drop[[:space:]]+function([[:space:]]+if[[:space:]]+exists)?)[[:space:]]+public\.[a-z_][a-z0-9_]*' "$@" \
  | sed -E 's/.*public\.//' | tr 'A-Z' 'a-z'; tr ',' '\n' <<<"$also"; } | grep -E '^[a-z_][a-z0-9_]*$' | sort -u | paste -sd, -)
# what a migration changes without a whole definition (Lead, 1 Dec: 1043 patched void_invoice by anchor and its file was
# never written): a body read to be patched, a function looked up by name, an `alter function`
anchored=$( { { grep -hoiE "pg_get_functiondef\\([[:space:]]*'public\\.[a-z_][a-z0-9_]*" "$@" || true; } | sed -E "s/.*public\\.//"
              { grep -hoiE "proname[[:space:]]*=[[:space:]]*'[a-z_][a-z0-9_]*'" "$@" || true; } | sed -E "s/.*'([a-z0-9_]+)'/\\1/"
              { grep -hoiE "alter[[:space:]]+function[[:space:]]+public\\.[a-z_][a-z0-9_]*" "$@" || true; } | sed -E "s/.*public\\.//"; } \
  | tr 'A-Z' 'a-z' | { grep -E '^[a-z_][a-z0-9_]*$' || true; } | sort -u)
extra=''
for n in $anchored; do [[ ",$names," == *",$n,"* ]] || extra=${extra:+$extra,}$n; done
if [[ -n "$extra" ]]; then
  echo "function_snapshot_predict: also writing what the migrations patch by anchor or alter: $extra"
  names=$(printf '%s,%s' "$names" "$extra" | tr ',' '\n' | grep . | sort -u | paste -sd, -)
fi
[[ -n "$names" ]] || { echo "function_snapshot_predict: the files name no function; nothing to predict"; exit 0; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
query=$(python3 "$here/scripts/function_snapshot.py" sql --only "$names")
[[ "$query" != *'$q$'* ]] || { echo "function_snapshot_predict: the query holds the quote tag" >&2; exit 70; }
{
  echo 'begin;'
  for f in "$@"; do cat "$f"; echo; done
  printf 'do $predict$ declare j text; begin execute $q$%s$q$ into j; raise exception %s, j; end $predict$;\nrollback;\n' \
    "$query" "'PREDICT%'"
} > "$work/predict.sql"
supabase db query --linked --project-ref "$project" -f "$work/predict.sql" > "$work/out" 2>&1 || true

python3 -I - "$work/out" "$work/answer.json" <<'PY'
import json, sys
raw = open(sys.argv[1], encoding='utf-8').read()
i = raw.find('PREDICT')
if i < 0:
    sys.stderr.write('function_snapshot_predict: the migrations did not reach the prediction:\n' + raw[-3000:] + '\n')
    sys.exit(1)
# the CLI answers {"error": {"message": "unexpected status 400: {\"message\": \"...PREDICT{...}...\"}"}}
outer = json.loads(raw[raw.index('{'):])
msg = outer['error']['message']
text = json.loads(msg[msg.index('{'):])['message']
body, _ = json.JSONDecoder().raw_decode(text[text.index('PREDICT') + 7:])
json.dump(body, open(sys.argv[2], 'w', encoding='utf-8'))
PY

snapshot="$here/supabase/schema/functions"
python3 "$here/scripts/function_snapshot.py" write "$work/answer.json" "$snapshot" --partial
IFS=, read -r -a wanted <<<"$names"
for n in "${wanted[@]}"; do
  if ! python3 -c 'import json,sys; sys.exit(0 if sys.argv[2] in json.load(open(sys.argv[1])) else 1)' "$work/answer.json" "$n"; then
    if [[ -f "$snapshot/$n.sql" ]]; then rm "$snapshot/$n.sql"; echo "function_snapshot_predict: $n is gone after the migrations: its file is removed"; fi
  fi
done
echo "function_snapshot_predict: $names"
# #4397 part 4: the share line a restatement of more than 80 lines carries, counted against the snapshot at the merge base
# with origin/master (migration_review_classes_test counts against the newest earlier definition: the same, unless an
# earlier migration of the branch restates the function too)
base=$(git -C "$here" merge-base HEAD origin/master 2>/dev/null || true)
if [[ -n "$base" ]]; then
  for n in "${wanted[@]}"; do
    [[ -f "$snapshot/$n.sql" ]] || continue
    git -C "$here" cat-file -e "$base:supabase/schema/functions/$n.sql" 2>/dev/null || continue
    git -C "$here" show "$base:supabase/schema/functions/$n.sql" | tail -n +3 > "$work/old.sql"
    tail -n +3 "$snapshot/$n.sql" > "$work/new.sql"
    lines=$(wc -l < "$work/new.sql" | tr -d ' ')
    ((lines > 80)) || continue
    added=$(git diff --no-index --numstat "$work/old.sql" "$work/new.sql" | awk '{print $1}' || true)
    echo "function_snapshot_predict: $n: -- restates NNNN: ${added:-0} of $lines lines change"
  done
fi
