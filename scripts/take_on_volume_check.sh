#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# A shop brings its whole list from another system, in the size it has: 2,000 customers, 5,000 items, and what stands of
# them in three places (15,000 openings in three files). Every file is brought, brought once more, taken back and brought
# again. In the end the same records stand as after the first time, with the same goods and costs, and no call took longer
# than LIMIT_MS: the server stops a person's call after eight seconds.
#
#   scripts/take_on_volume_check.sh DATABASE_URL
#
# One session does it all in some minutes, so scripts/races_run.sh starts it on the nightly run only, or when it is named.
# Its business stays behind: give it a database of its own, as the runner does.
set -euo pipefail
url=${1:?usage: take_on_volume_check.sh DATABASE_URL}
LIMIT_MS=${LIMIT_MS:-5000}
CUSTOMERS=${CUSTOMERS:-2000}
ITEMS=${ITEMS:-5000}
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT

owner=$(uuidgen | tr 'A-Z' 'a-z')
claims="{\"sub\":\"$owner\",\"role\":\"authenticated\",\"aal\":\"aal2\"}"
ws=$(psql "$url" -X -qAt -v ON_ERROR_STOP=1 <<SQL | tail -1
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('$owner', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$owner@take-on-volume.test', '', now(), now(), now());
begin;
select set_config('request.jwt.claims', '$claims', true);
set local role authenticated;
select public.create_workspace('Take-on volume', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null) as ws \gset
reset role;
commit;
update public.workspaces set feature_flags = coalesce(feature_flags, '{}'::jsonb)
  || '{"purchases": true, "supplyExpenses": true, "stockManagement": true, "stockLots": true, "services": true}' where id = :'ws';
insert into public.stock_locations (workspace_id, kind, code, name) select :'ws', 'warehouse', 'P' || n, 'Place ' || n from generate_series(1, 3) n;
\echo :ws
SQL
)
[[ "$ws" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::the business was not made: '$ws'" >&2; exit 1; }

# Runs the statements on its input as the owner, each a transaction of its own as the app's calls are, and says after each
# how long it took. The longest is kept under the name $1 with its place among them, and what they answered is passed on.
as_owner() {
  local out
  out=$({ printf '%s\n' "select set_config('request.jwt.claims', '$claims', false) as claims \\gset" 'set role authenticated;' '\timing on'; cat; } |
    psql "$url" -X -qAt -v ON_ERROR_STOP=1)
  awk -v name="$1" '/^Time: / { n++; if ($2 + 0 > most) { most = $2 + 0; at = n } } END { printf "%s|%d|%d of %d\n", name, most, at, n }' <<<"$out" >>"$work/times"
  grep -v '^Time: ' <<<"$out"
}

# stage KIND LETTER ROWS: brings a file whose fingerprint is the letter and whose rows the query makes; answers its batch
stage() {
  as_owner "stage $1" <<SQL
select jsonb_agg(r) as rows from ($3) made(r) \gset
select public.take_on_stage_v1('$ws', gen_random_uuid(), '$1', '$1.csv', repeat('$2', 64), :'rows') ->> 'batch_id';
SQL
}

# calls STEP KIND BATCH LINES: calls check, apply or undo as often as so many lines need: a check looks at 100 lines a call,
# because it also asks for each who is here already; the other two take 200. Answers what the last
# call says: the state, and how many lines are to check, to write, standing and known; for undo also how many are in use.
calls() {
  local lines=200
  [ "$1" != check ] || lines=100
  as_owner "$1 $2" <<SQL | tail -1
select format('select concat_ws('' '', a ->> ''state'', a ->> ''left'', a ->> ''to_write'', a ->> ''written'', a #>> ''{counts,known}'', a ->> ''in_use_count'')
  from public.%I(%L, %L) a', 'take_on_$1_v1', '$ws', '$3') from generate_series(1, ($4 + $lines - 1) / $lines) \gexec
SQL
}

# bring KIND LETTER LINES ROWS: a file is brought, checked and written to its end; answers its batch. The server counts its
# tables between the two, as its upkeep does at some moment of every long list: the writing starts with the plans for
# tables that are still empty and has to stay quick while they fill.
bring() {
  local batch
  batch=$(stage "$1" "$2" "$4")
  expect "$1: every line is checked and accepted" "$(calls check "$1" "$batch" "$3")" "staged 0 $3 0 0"
  q analyze
  expect "$1: every line is written" "$(calls apply "$1" "$batch" "$3")" "applied 0 0 $3 0"
  echo "$batch"
}

customer_rows="select jsonb_build_object('key', 'C-' || n, 'company', 'Customer ' || n, 'email', 'c' || n || '@take-on-volume.test',
  'street', n || ' rue du Port', 'postal_code', '34000', 'city', 'Montpellier', 'country_code', 'FR') from generate_series(1, $CUSTOMERS) n"
item_rows="select jsonb_build_object('key', 'I-' || n, 'name', 'Item ' || n, 'unit', 'piece', 'price', trim_scale((n % 500 + 100) / 100.0)::text,
  'barcode', 'V' || lpad(n::text, 8, '0'), 'home_place', 'P1') from generate_series(1, $ITEMS) n"
stock_rows() {
  echo "select jsonb_build_object('item', 'I-' || n, 'place', 'P$1', 'quantity', (n % 17 + 1)::text, 'unit_cost', trim_scale((n % 90 + 10) / 10.0)::text)
    from generate_series(1, $ITEMS) n"
}

# Every file of the shop, in the order a person brings them.
bring_all() {
  customers=$(bring customers a "$CUSTOMERS" "$customer_rows")
  items=$(bring items b "$ITEMS" "$item_rows")
  first=$(bring stock c "$ITEMS" "$(stock_rows 1)")
  second=$(bring stock d "$ITEMS" "$(stock_rows 2)")
  third=$(bring stock e "$ITEMS" "$(stock_rows 3)")
}

# What stands: how many customers, items and openings, and one fingerprint of which records they are, how much there is of
# each item in each place and what it cost.
stands() {
  q "with c as (
       select r.key || r.record_id k from public.take_on_rows r join public.billing_parties p on p.member_id = r.record_id
        where r.batch_id = '$customers' and p.archived_at is null
     ), i as (
       select r.key || r.record_id k from public.take_on_rows r join public.services s on s.id = r.record_id where r.batch_id = '$items' and s.active
     ), g as (
       select concat_ws(' ', b.item_id, b.location_id, trim_scale(sum(b.quantity)), trim_scale(round(sum(b.quantity * t.total_cost_minor / t.quantity_received), 2))) k
         from public.stock_balances b join public.stock_lots t on t.id = b.lot_id
        where b.workspace_id = '$ws' and b.quantity > 0 and not public.stock_place_is_virtual(b.location_id) group by b.item_id, b.location_id
     )
     select concat_ws(' ', (select count(*) from c), (select count(*) from i), (select count(*) from g),
       md5(concat((select string_agg(k, ',' order by k) from c), (select string_agg(k, ',' order by k) from i), (select string_agg(k, ',' order by k) from g))))"
}

bring_all
before=$(stands)
expect "everything stands" "${before% *}" "$CUSTOMERS $ITEMS $((3 * ITEMS))"

# brought once more: the same file is the same batch and writes nothing, and another file with the same customers knows them
expect "the same items' file is the same batch" "$(stage items b "$item_rows")" "$items"
expect "nothing is written twice" "$(calls apply items "$items" 1)" "applied 0 0 $ITEMS 0"
other=$(stage customers f "$customer_rows")
expect "another file knows every customer" "$(calls check customers "$other" "$CUSTOMERS")" "staged 0 0 0 $CUSTOMERS"
expect "nothing has changed" "$(stands)" "$before"

# taken back, what refers to a record first
for batch in "$third" "$second" "$first"; do
  expect "a stock file is taken back" "$(calls undo stock "$batch" "$ITEMS")" "undone $ITEMS 0 0 0 0"
done
expect "the items' file is taken back" "$(calls undo items "$items" "$ITEMS")" "undone $ITEMS 0 0 0 0"
expect "the customers' file is taken back" "$(calls undo customers "$customers" "$CUSTOMERS")" "undone $CUSTOMERS 0 0 0 0"
after=$(stands)
expect "nothing stands" "${after% *}" "0 0 0"

bring_all
expect "the same customers, items, goods and costs stand again" "$(stands)" "$before"

echo "the longest call of each step, in ms:"
awk -F'|' '$2 > most[$1] { most[$1] = $2; at[$1] = $3 } END { for (n in most) printf "%6d  %s, call %s\n", most[n], n, at[n] }' "$work/times" | sort -rn
slow=$(awk -F'|' -v limit="$LIMIT_MS" '$2 > limit { print $1 " " $2 " ms (call " $3 ")" }' "$work/times" | sort -u)
[[ -z "$slow" ]] || { echo "::error::longer than $LIMIT_MS ms: ${slow//$'\n'/, }" >&2; exit 1; }
echo "take-on volume: $CUSTOMERS customers, $ITEMS items and $((3 * ITEMS)) openings, brought, taken back and brought again in $SECONDS s"
