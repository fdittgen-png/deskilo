#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# What a supplier owes is used once, by a bill or by money. One session uses the
# whole credit of 97.59 for a later bill while another matches 97.59 of money in
# to the same credit, and then the other way round with a second credit: the
# second session waits for the first, counts what that one used and is refused
# (above_credit for the bill, nothing_left for the money). A single pgTAP
# transaction cannot show this, so each session is its own psql process on a
# disposable database.
# Afterwards each credit was used once and nothing is left of it. Fresh ids per
# run; a recorded settlement cannot be deleted, so the cleanup removes what it
# can and a failure is a warning.
# A holder that never took its lock or a contender that never waited fails the
# script: nothing here can pass empty.
set -euo pipefail
url=${1:?usage: supplier_refund_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
owner=$(uid)
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  if [[ -n "${ws:-}" ]]; then
    psql "$url" -X -q -v ON_ERROR_STOP=1 >/dev/null 2>&1 <<SQL ||
delete from public.workspaces where id = '$ws';
SQL
      echo "::warning::supplier refund race fixture cleanup failed" >&2
  fi
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
fixture=$(psql "$url" -X -qAt -v ON_ERROR_STOP=1 <<SQL | tail -1
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('$owner', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$owner@refund-race.test', '', now(), now(), now());
begin;
select set_config('request.jwt.claims', '{"sub":"$owner","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select public.create_workspace('Refund race', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null) as ws \gset
reset role;
commit;
update public.workspaces
   set feature_flags = coalesce(feature_flags, '{}'::jsonb) || '{"services": true, "supplyExpenses": true, "purchases": true, "bankImport": true}'
 where id = :'ws';
select id as me from public.members where workspace_id = :'ws' and user_id = '$owner' \gset
insert into public.suppliers (workspace_id, supplier_number, name, status, country_code)
values (:'ws', '9001', 'Atelier Plume', 'active', 'FR') returning id as sup \gset
insert into public.purchase_documents (workspace_id, kind, currency, supplier_id, original_reference, original_date, submitter_member_id, payer_kind)
select :'ws', 'bill', 'EUR', :'sup', ref, current_date - 9, :'me', 'unpaid' from unnest(array['PAID', 'LATER-1', 'LATER-2']) ref;
select id as paid from public.purchase_documents where workspace_id = :'ws' and original_reference = 'PAID' \gset
insert into public.purchase_documents (workspace_id, kind, currency, supplier_id, original_reference, original_date, submitter_member_id, payer_kind, original_document_id)
values (:'ws', 'credit_note', 'EUR', :'sup', 'NOTE', current_date - 5, :'me', 'unpaid', :'paid') returning id as note \gset
insert into public.purchase_documents (workspace_id, kind, currency, supplier_id, original_reference, original_date, submitter_member_id, payer_kind, original_document_id)
values (:'ws', 'credit_note', 'EUR', :'sup', 'NOTE-2', current_date - 5, :'me', 'unpaid', :'paid') returning id as note2 \gset
select public.purchase_write_lines(:'ws', d.id, jsonb_build_array(jsonb_build_object('gross_cents', case d.kind when 'bill' then 79343 else 9759 end,
         'net_cents', case d.kind when 'bill' then 79343 else 9759 end, 'tax_cents', 0, 'recognition_kind', 'operating')))
  from public.purchase_documents d where d.workspace_id = :'ws';
update public.purchase_documents set state = 'pending' where workspace_id = :'ws';
update public.purchase_documents set state = 'approved', decided_by_member_id = :'me', decided_at = now() where workspace_id = :'ws';
insert into public.purchase_obligations (workspace_id, purchase_id, creditor_kind, creditor_supplier_id, amount_cents, currency)
select :'ws', d.id, 'supplier', :'sup', 79343, 'EUR' from public.purchase_documents d where d.workspace_id = :'ws' and d.kind = 'bill';
insert into public.purchase_supplier_credits (workspace_id, supplier_id, credit_document_id, currency, amount_cents)
values (:'ws', :'sup', :'note', 'EUR', 9759) returning id as credit \gset
insert into public.purchase_supplier_credits (workspace_id, supplier_id, credit_document_id, currency, amount_cents)
values (:'ws', :'sup', :'note2', 'EUR', 9759) returning id as credit2 \gset
insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
values (:'ws', 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('5', 64), current_date - 9, current_date) returning id as st \gset
insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date, amount_cents, currency, transaction_id, line_hash)
select :'st', :'ws', 'FR7630006000011234567890189', n, current_date - 1, current_date - 1, 9759, 'EUR', 'T' || n, repeat(n::text, 64) from generate_series(1, 2) n;
select id as l1 from public.bank_statement_lines where statement_id = :'st' and position = 1 \gset
select id as l2 from public.bank_statement_lines where statement_id = :'st' and position = 2 \gset
select o.id as o1 from public.purchase_obligations o join public.purchase_documents d on d.id = o.purchase_id where o.workspace_id = :'ws' and d.original_reference = 'LATER-1' \gset
select o.id as o2 from public.purchase_obligations o join public.purchase_documents d on d.id = o.purchase_id where o.workspace_id = :'ws' and d.original_reference = 'LATER-2' \gset
\echo :ws :credit :credit2 :o1 :o2 :l1 :l2
SQL
)
read -r ws credit credit2 o1 o2 l1 l2 <<<"$fixture"
for v in "$ws" "$credit" "$credit2" "$o1" "$o2" "$l1" "$l2"; do
  [[ "$v" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::fixture incomplete: '$fixture'" >&2; exit 1; }
done
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
as_owner="select set_config('request.jwt.claims', '{\"sub\":\"$owner\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"
revision() { q "select revision from public.purchase_obligations where id = '$1'"; }
# use CREDIT OBLIGATION: the whole credit for that bill, at the revision it has now
use() { echo "$as_owner select 'used' from (select public.use_supplier_credit_v1('$ws', '$1', '$2', $(revision "$2"), 9759, '$(uid)')) x;"; }
# money LINE CREDIT: the movement in matched to that credit
money() { echo "$as_owner select 'used' from (select public.match_bank_line_supplier_credit_v1('$1', '$2', '$(uid)')) x;"; }
# taken CREDIT: the uses for a bill and the refunds of the credit, and what is left of it
taken() {
  q "select (select count(*) from public.purchase_settlement_allocations where supplier_credit_id = '$1') || '/'
         || (select count(*) from public.purchase_supplier_refunds where supplier_credit_id = '$1') || '/'
         || public.purchase_supplier_credit_left('$1')"
}
# until_done MESSAGE COMMAND...: waits for the command to succeed, and fails the script when it never does
until_done() {
  local name=$1 i=0
  shift
  while (( i < 100 )); do "$@" && return 0; sleep 0.1; ((i+=1)); done
  echo "::error::$name" >&2
  return 1
}
waits() { [[ $(q "select count(*) from pg_stat_activity where application_name = 'supplier-refund-race' and wait_event_type = 'Lock'") != 0 ]]; }

# race FIRST SECOND REFUSAL: the first holds its transaction open until the second waits on a lock; the second is refused
race() {
  local holder contender
  rm -f "$scratch/ready"
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/holder" 2>&1 <<SQL &
begin;
$1
reset role;
\! touch '$scratch/ready'
select pg_sleep(4);
commit;
SQL
  holder=$!
  until_done 'the holder did not take its lock' test -e "$scratch/ready"
  PGAPPNAME=supplier-refund-race psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose >"$scratch/contender" 2>&1 <<SQL &
begin;
$2
commit;
SQL
  contender=$!
  until_done 'the contender did not wait on a lock' waits
  wait "$holder"
  wait "$contender" || true
  grep -qx used "$scratch/holder" || { echo "::error::the first session did not use the credit" >&2; cat "$scratch/holder" >&2; exit 1; }
  grep -q "$3" "$scratch/contender" || { echo "::error::the second session was not refused with $3" >&2; cat "$scratch/contender" >&2; exit 1; }
}

race "$(use "$credit" "$o1")" "$(money "$l1" "$credit")" nothing_left
expect "the bill used the credit, the money did not" "$(taken "$credit")" "1/0/0"
expect "the movement of the refused session is open" "$(q "select public.bank_line_status(l) from public.bank_statement_lines l where l.id = '$l1'")" "open"
race "$(money "$l2" "$credit2")" "$(use "$credit2" "$o2")" above_credit
expect "the money used the credit, the bill did not" "$(taken "$credit2")" "0/1/0"
echo "supplier refund race: a credit of 97.59 used by a bill and by money at once is used exactly once"
