#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# #4563 -- the ONE prediction step of a lane's migrations: in a single rolled-back transaction on the dev project it
# applies them (in order: every one not yet on dev), then reads both what the database job compares -- the contract lines
# (assets/instance/contract.txt) and the function bodies (supabase/schema/functions/) -- and smuggles both out in the
# aborting RAISE. Nothing is applied. It replaces running tool/contract_predict.dart sql|apply and
# tool/function_snapshot_predict.sh one after the other (#4397), which replayed the migrations twice.
#
#   tool/migration_predict.sh [--also name,name] [--applied] [supabase/migrations/NNNN_x.sql ...]
#
# --applied: the files given are already on dev; they name what to read and nothing is applied (the proof that the
# prediction reproduces the committed contract and snapshot, on migrations dev and the replay both hold).
#
# The contract lines are those of every routine the migrations create, drop, patch by anchor or change with `alter
# function` (its volatility, security and search_path, and the body digest pg_get_functiondef prints them into), and of
# every constraint and trigger of a table they create or change (`tool/contract_predict.dart query|splice`); and, read in
# the same transaction, every contract line that differs before and after them -- a constraint rewritten by dynamic SQL
# (1049's event type checks), a patch loop naming its routines in data -- so nothing is left unpredicted. A line read
# after an anchored patch is dev's, which may have drifted from the replay: the database job's comparison stays the proof,
# and its contract.txt and report/functions/ are then what to commit. With --applied there is no before: only the named
# scope is read, and a patch loop naming its routines in data is reported (exit 2).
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
applied=''
while [[ "${1:-}" == --* ]]; do
  case $1 in
    --also) also=${2:?--also needs names}; shift 2 ;;
    --applied) applied=1; shift ;;
    *) echo "migration_predict: unknown option $1" >&2; exit 64 ;;
  esac
done
for f in "$@"; do [[ -f "$f" ]] || { echo "migration_predict: no file $f" >&2; exit 66; }; done
[[ -d "$here/supabase/schema/functions" && -f "$here/scripts/function_snapshot.py" ]] || {
  echo "migration_predict: this branch has no supabase/schema/functions/ (it predates the snapshot): merge the int branch first" >&2
  exit 69
}

# what dev lacks: every repository migration above its schema version, in order
dev_version=$(supabase db query --linked --project-ref "$project" -o json "select version from public.deskilo_schema_version" 2>/dev/null \
  | python3 -I -c 'import json,sys; d=json.load(sys.stdin); rows=d if isinstance(d,list) else d.get("rows",[]); print(rows[0]["version"] if rows else "")' 2>/dev/null || true)
[[ "$dev_version" =~ ^[0-9]+$ ]] || { echo "migration_predict: could not read dev's schema version" >&2; exit 69; }
if ! compgen -G "$here/supabase/migrations/$(printf '%04d' "$dev_version")_*.sql" >/dev/null; then
  echo "migration_predict: dev is at $dev_version, and this branch has no migration $dev_version: it is behind dev; merge the int branch first" >&2
  exit 65
fi
pending=()
for f in "$here"/supabase/migrations/[0-9]*_*.sql; do
  n=$(basename "$f"); n=${n%%_*}
  ((10#$n > dev_version)) && pending+=("supabase/migrations/$(basename "$f")")
done
given=()
if [[ -n "$applied" ]]; then
  ((${#pending[@]} == 0)) || { echo "migration_predict: --applied, but dev lacks ${pending[*]}" >&2; exit 64; }
  (($# > 0)) || { echo "migration_predict: --applied needs the files to read" >&2; exit 64; }
fi
for f in "$@"; do
  rel=supabase/migrations/$(basename "$f")
  [[ " ${pending[*]-} " == *" $rel "* ]] || given+=("$f")
done
set -- ${pending[@]+"${pending[@]}"} ${given[@]+"${given[@]}"}
(($# > 0)) || { echo "migration_predict: dev is at $dev_version and nothing in this branch is above it; name a migration" >&2; exit 64; }
if [[ -n "$applied" ]]; then
  echo "migration_predict: dev is at $dev_version; reading what these already applied files change: $*"
else
  echo "migration_predict: dev is at $dev_version; applying in order: $*"
fi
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
  echo "migration_predict: also writing what the migrations patch by anchor or alter: $extra"
  names=$(printf '%s,%s' "$names" "$extra" | tr ',' '\n' | grep . | sort -u | paste -sd, -)
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
if [[ -n "$names" ]]; then
  query=$(python3 "$here/scripts/function_snapshot.py" sql --only "$names")
else
  echo "migration_predict: the files name no function; only their contract lines are read"
  query="select '{}'::text"
fi
[[ "$query" != *'$q$'* ]] || { echo "migration_predict: the query holds the quote tag" >&2; exit 70; }
contract_exit=0
contract_query=$(dart run "$here/tool/contract_predict.dart" query "$@" 2>"$work/contract.err") || contract_exit=$?
sed 's/Running build hooks\.\.\.//g' "$work/contract.err" | grep . >&2 || true
((contract_exit == 0 || contract_exit == 2)) || { echo "migration_predict: contract_predict query failed ($contract_exit)" >&2; exit 70; }
[[ -n "${contract_query// /}" ]] || contract_query='select null::json as lines'
[[ "$contract_query" != *'$c$'* ]] || { echo "migration_predict: the contract query holds the quote tag" >&2; exit 70; }
full_query=$(dart run "$here/tool/contract_predict.dart" full 2>/dev/null)
[[ "$full_query" == *'json_agg'* && "$full_query" != *'$f$'* ]] || { echo "migration_predict: contract_predict full failed" >&2; exit 70; }
if [[ -n "$applied" ]]; then
  # nothing applied: the lines of what the files name, as dev holds them
  {
    echo 'begin;'
    printf 'do $predict$ declare j text; c text; begin execute $q$%s$q$ into j; execute $c$%s$c$ into c; raise exception %s, json_build_object(%s, j::json, %s, coalesce(c::json, %s))::text; end $predict$;\nrollback;\n' \
      "$query" "${contract_query%;}" "'PREDICT%'" "'functions'" "'contract'" "'[]'::json"
  } > "$work/predict.sql"
else
  # the whole contract before the migrations and after them, in their transaction: every line that changed is owned,
  # however the migration changed it (a constraint rewritten by dynamic SQL, a patch loop naming its routines in data)
  contract_exit=0
  {
    echo 'begin;'
    printf 'create temp table _predict_before on commit drop as %s;\n' "$full_query"
    for f in "$@"; do cat "$f"; echo; done
    printf 'do $predict$ declare j text; c text; a json; added json; removed json; begin execute $q$%s$q$ into j; execute $c$%s$c$ into c; execute $f$%s$f$ into a;\n' \
      "$query" "${contract_query%;}" "$full_query"
    printf '  select coalesce(json_agg(x), %s) into added from json_array_elements_text(a) x where x not in (select json_array_elements_text(lines) from _predict_before);\n' "'[]'::json"
    printf '  select coalesce(json_agg(x), %s) into removed from (select json_array_elements_text(lines) x from _predict_before) b where x not in (select json_array_elements_text(a));\n' "'[]'::json"
    printf '  raise exception %s, json_build_object(%s, j::json, %s, json_build_object(%s, coalesce(c::json, %s), %s, added, %s, removed))::text; end $predict$;\nrollback;\n' \
      "'PREDICT%'" "'functions'" "'contract'" "'scoped'" "'[]'::json" "'added'" "'removed'"
  } > "$work/predict.sql"
fi
supabase db query --linked --project-ref "$project" -f "$work/predict.sql" > "$work/out" 2>&1 || true

python3 -I - "$work/out" "$work/answer.json" "$work/contract.json" <<'PY'
import json, sys
raw = open(sys.argv[1], encoding='utf-8').read()
i = raw.find('PREDICT')
if i < 0:
    sys.stderr.write('migration_predict: the migrations did not reach the prediction:\n' + raw[-3000:] + '\n')
    sys.exit(1)
# the CLI answers {"error": {"message": "unexpected status 400: {\"message\": \"...PREDICT{...}...\"}"}}
outer = json.loads(raw[raw.index('{'):])
msg = outer['error']['message']
text = json.loads(msg[msg.index('{'):])['message']
body, _ = json.JSONDecoder().raw_decode(text[text.index('PREDICT') + 7:])
json.dump(body['functions'] or {}, open(sys.argv[2], 'w', encoding='utf-8'))
json.dump(body['contract'] if body['contract'] is not None else [], open(sys.argv[3], 'w', encoding='utf-8'))
PY
dart run "$here/tool/contract_predict.dart" splice "$work/contract.json" "$@" 2>&1 | sed 's/Running build hooks\.\.\.//g' | grep . || true

snapshot="$here/supabase/schema/functions"
python3 "$here/scripts/function_snapshot.py" write "$work/answer.json" "$snapshot" --partial
wanted=()
[[ -z "$names" ]] || IFS=, read -r -a wanted <<<"$names"
for n in ${wanted[@]+"${wanted[@]}"}; do
  if ! python3 -c 'import json,sys; sys.exit(0 if sys.argv[2] in json.load(open(sys.argv[1])) else 1)' "$work/answer.json" "$n"; then
    if [[ -f "$snapshot/$n.sql" ]]; then rm "$snapshot/$n.sql"; echo "migration_predict: $n is gone after the migrations: its file is removed"; fi
  fi
done
echo "migration_predict: $names"
# #4397 part 4: the share line a restatement of more than 80 lines carries, counted against the snapshot at the merge base
# with origin/master (migration_review_classes_test counts against the newest earlier definition: the same, unless an
# earlier migration of the branch restates the function too)
base=$(git -C "$here" merge-base HEAD origin/master 2>/dev/null || true)
if [[ -n "$base" ]]; then
  for n in ${wanted[@]+"${wanted[@]}"}; do
    [[ -f "$snapshot/$n.sql" ]] || continue
    git -C "$here" cat-file -e "$base:supabase/schema/functions/$n.sql" 2>/dev/null || continue
    git -C "$here" show "$base:supabase/schema/functions/$n.sql" | tail -n +3 > "$work/old.sql"
    tail -n +3 "$snapshot/$n.sql" > "$work/new.sql"
    lines=$(wc -l < "$work/new.sql" | tr -d ' ')
    ((lines > 80)) || continue
    added=$(git diff --no-index --numstat "$work/old.sql" "$work/new.sql" | awk '{print $1}' || true)
    echo "migration_predict: $n: -- restates NNNN: ${added:-0} of $lines lines change"
  done
fi
exit "$contract_exit"
