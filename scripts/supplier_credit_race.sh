#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# What a supplier owes is used once. Two sessions use the whole credit of 97.59
# at the same moment, each for another later bill of that supplier: each bill
# still has the revision its session read, so only the credit itself can stop
# the second one. It waits for the first, counts what that one used and is
# refused (above_credit). A single pgTAP transaction cannot show this, so each
# session is its own psql process on a disposable database.
# Afterwards one use of 97.59 stands, nothing is left, and the bill of the loser
# is untouched. Fresh ids per run; a recorded settlement cannot be deleted, so
# the cleanup removes what it can and a failure is a warning.
# A holder that never took its lock or a contender that never waited fails the
# script: nothing here can pass empty.
set -euo pipefail
url=${1:?usage: supplier_credit_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
owner=$(uid)
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  if [[ -n "${ws:-}" ]]; then
    psql "$url" -X -q -v ON_ERROR_STOP=1 >/dev/null 2>&1 <<SQL ||
delete from public.workspaces where id = '$ws';
SQL
      echo "::warning::supplier credit race fixture cleanup failed" >&2
  fi
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
fixture=$(psql "$url" -X -qAt -v ON_ERROR_STOP=1 <<SQL | tail -1
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('$owner', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$owner@credit-race.test', '', now(), now(), now());
begin;
select set_config('request.jwt.claims', '{"sub":"$owner","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select public.create_workspace('Credit race', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null) as ws \gset
reset role;
commit;
update public.workspaces
   set feature_flags = coalesce(feature_flags, '{}'::jsonb) || '{"services": true, "supplyExpenses": true, "purchases": true}'
 where id = :'ws';
select id as me from public.members where workspace_id = :'ws' and user_id = '$owner' \gset
insert into public.suppliers (workspace_id, supplier_number, name, status, country_code)
values (:'ws', '9001', 'Atelier Plume', 'active', 'FR') returning id as sup \gset
insert into public.purchase_documents (workspace_id, kind, currency, supplier_id, original_reference, original_date, submitter_member_id, payer_kind)
select :'ws', 'bill', 'EUR', :'sup', ref, current_date - 9, :'me', 'unpaid' from unnest(array['PAID', 'LATER-1', 'LATER-2']) ref;
select id as paid from public.purchase_documents where workspace_id = :'ws' and original_reference = 'PAID' \gset
insert into public.purchase_documents (workspace_id, kind, currency, supplier_id, original_reference, original_date, submitter_member_id, payer_kind, original_document_id)
values (:'ws', 'credit_note', 'EUR', :'sup', 'NOTE', current_date - 5, :'me', 'unpaid', :'paid') returning id as note \gset
select public.purchase_write_lines(:'ws', d.id, jsonb_build_array(jsonb_build_object('gross_cents', case d.kind when 'bill' then 79343 else 9759 end,
         'net_cents', case d.kind when 'bill' then 79343 else 9759 end, 'tax_cents', 0, 'recognition_kind', 'operating')))
  from public.purchase_documents d where d.workspace_id = :'ws';
update public.purchase_documents set state = 'pending' where workspace_id = :'ws';
update public.purchase_documents set state = 'approved', decided_by_member_id = :'me', decided_at = now() where workspace_id = :'ws';
insert into public.purchase_obligations (workspace_id, purchase_id, creditor_kind, creditor_supplier_id, amount_cents, currency)
select :'ws', d.id, 'supplier', :'sup', 79343, 'EUR' from public.purchase_documents d where d.workspace_id = :'ws' and d.kind = 'bill';
insert into public.purchase_supplier_credits (workspace_id, supplier_id, credit_document_id, currency, amount_cents)
values (:'ws', :'sup', :'note', 'EUR', 9759) returning id as credit \gset
select o.id as o1 from public.purchase_obligations o join public.purchase_documents d on d.id = o.purchase_id where o.workspace_id = :'ws' and d.original_reference = 'LATER-1' \gset
select o.id as o2 from public.purchase_obligations o join public.purchase_documents d on d.id = o.purchase_id where o.workspace_id = :'ws' and d.original_reference = 'LATER-2' \gset
\echo :ws :credit :o1 :o2
SQL
)
read -r ws credit o1 o2 <<<"$fixture"
for v in "$ws" "$credit" "$o1" "$o2"; do
  [[ "$v" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::fixture incomplete: '$fixture'" >&2; exit 1; }
done
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
as_owner="select set_config('request.jwt.claims', '{\"sub\":\"$owner\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"
revision() { q "select revision from public.purchase_obligations where id = '$1'"; }
# use OBLIGATION REQUEST: the whole credit for that bill, at the revision it has now
use() { echo "$as_owner select 'used' from (select public.use_supplier_credit_v1('$ws', '$credit', '$1', $(revision "$1"), 9759, '$2')) x;"; }
uses() { q "select count(*) || '/' || coalesce(sum(amount_cents), 0) from public.purchase_settlement_allocations where $1"; }
# until_done MESSAGE COMMAND...: waits for the command to succeed, and fails the script when it never does
until_done() {
  local name=$1 i=0
  shift
  while (( i < 100 )); do "$@" && return 0; sleep 0.1; ((i+=1)); done
  echo "::error::$name" >&2
  return 1
}
waits() { [[ $(q "select count(*) from pg_stat_activity where application_name = 'supplier-credit-race' and wait_event_type = 'Lock'") != 0 ]]; }

win=$(uid)
first=$(use "$o1" "$win"); second=$(use "$o2" "$(uid)"); before=$(revision "$o2")
psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/holder" 2>&1 <<SQL &
begin;
$first
reset role;
\! touch '$scratch/ready'
select pg_sleep(4);
commit;
SQL
holder=$!
until_done 'the holder did not take its lock' test -e "$scratch/ready"
PGAPPNAME=supplier-credit-race psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose >"$scratch/contender" 2>&1 <<SQL &
begin;
$second
commit;
SQL
contender=$!
until_done 'the contender did not wait on a lock' waits
wait "$holder"
wait "$contender" || true
grep -qx used "$scratch/holder" || { echo "::error::the first session did not use the credit" >&2; cat "$scratch/holder" >&2; exit 1; }
grep -q above_credit "$scratch/contender" || { echo "::error::the second session was not refused with above_credit" >&2; cat "$scratch/contender" >&2; exit 1; }
expect "the credit is used exactly once" "$(uses "supplier_credit_id = '$credit'")" "1/9759"
expect "nothing is left of it" "$(q "select public.purchase_supplier_credit_left('$credit')")" "0"
expect "the bill of the refused session is untouched" "$(uses "obligation_id = '$o2'")/$(revision "$o2")" "0/0/$before"
q "$first" >/dev/null
expect "the first request sent again uses nothing more" "$(uses "supplier_credit_id = '$credit'")" "1/9759"
echo "supplier credit race: 97.59 used by two sessions at once is used exactly once"
