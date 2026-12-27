#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# A teacher's fees are owed once while two people work at the same moment. pgTAP 975 runs in one transaction and cannot show
# it; here each side is its own psql process on CI's disposable database.
#   (C) two people confirm the same statement. The second WAITS, then answers the bill the first one made;
#   (A) the generated bill is being approved while the teacher's invoice is linked. The link WAITS, then withdraws the bill,
#       which nobody paid: the invoice is what is owed once it is approved;
#   (P) the approved bill is being paid in part while the invoice is linked. The link WAITS, then files the invoice as the
#       evidence of the bill, which stays the one that is owed;
#   (I) the invoice is being linked while the generated bill is approved. The approval WAITS, then is refused: the bill was
#       withdrawn, and the invoice is what is owed once it is approved.
# A holder that never took its lock, or a contender that never waited, fails the script: nothing here can pass empty.
# Fresh ids per run; the database is disposable, so nothing is cleaned up.
set -euo pipefail
url=${1:?usage: session_fee_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
ws=$(uid); owner=$(uid); second=$(uid); service=$(uid)
emil=$(uid); emil_contract=$(uid); emil_supplier=$(uid); noor=$(uid); noor_contract=$(uid); noor_supplier=$(uid)
iva=$(uid); iva_contract=$(uid); iva_supplier=$(uid)
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  touch "$scratch/go"
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
# as PERSON: what follows in the transaction runs as that person
as() { echo "select set_config('request.jwt.claims', '{\"sub\":\"$1\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"; }
psql "$url" -X -q -v ON_ERROR_STOP=1 <<SQL
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select id::uuid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', id || '@fee-race.test', '', now(), now(), now()
  from (values ('$owner'), ('$second')) v(id);
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, role_permissions, feature_flags)
values ('$ws', 'Fee race', 'FR', 'EUR', 'Europe/Paris', '$owner',
        '{"admin": ["managePurchases", "approveExpenses", "viewFinances"], "member": []}',
        '{"services": true, "sessions": true, "moneyTab": true, "purchases": true, "sessionFreelanceFees": true}');
insert into public.members (workspace_id, user_id, is_owner, is_admin, status)
values ('$ws', '$owner', true, true, 'active'), ('$ws', '$second', false, true, 'active');
insert into public.suppliers (id, workspace_id, supplier_number, name)
values ('$emil_supplier', '$ws', '1', 'Emil Massage'), ('$noor_supplier', '$ws', '2', 'Noor Yoga'), ('$iva_supplier', '$ws', '3', 'Iva Pilates');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery)
values ('$service', '$ws', 'Massage', 6000, 60, 'class', 10, 'online');
insert into public.session_practitioners (id, workspace_id, display_name) values ('$emil', '$ws', 'Emil'), ('$noor', '$ws', 'Noor'), ('$iva', '$ws', 'Iva');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
values ('$ws', '$emil', '$service'), ('$ws', '$noor', '$service'), ('$ws', '$iva', '$service');
-- a contract and its supplier are written together: the link is checked when the transaction ends
begin;
insert into public.session_practitioner_engagements (id, workspace_id, practitioner_id, kind, valid_from)
values ('$emil_contract', '$ws', '$emil', 'contractor', '2026-01-01'), ('$noor_contract', '$ws', '$noor', 'contractor', '2026-01-01'),
       ('$iva_contract', '$ws', '$iva', 'contractor', '2026-01-01');
insert into public.session_practitioner_engagement_suppliers (engagement_id, workspace_id, supplier_id)
values ('$emil_contract', '$ws', '$emil_supplier'), ('$noor_contract', '$ws', '$noor_supplier'), ('$iva_contract', '$ws', '$iva_supplier');
commit;
insert into public.session_fee_rules (workspace_id, engagement_id, basis, amount_minor, currency, valid_from)
values ('$ws', '$emil_contract', 'session', 2500, 'EUR', '2026-01-01'), ('$ws', '$noor_contract', 'session', 2500, 'EUR', '2026-01-01'),
       ('$ws', '$iva_contract', 'session', 2500, 'EUR', '2026-01-01');
-- two hours each, on the tenth and the eleventh of the month before this one
insert into public.sessions (workspace_id, service_id, practitioner_id, starts_at, ends_at, capacity, origin, state)
select '$ws', '$service', p.id, d.at, d.at + interval '1 hour', 10, 'single', 'completed'
  from (values ('$emil'::uuid, 9), ('$noor'::uuid, 14), ('$iva'::uuid, 17)) p(id, hour)
  cross join generate_series(9, 10) n
  cross join lateral (select (date_trunc('month', now() at time zone 'Europe/Paris') - interval '1 month'
                              + make_interval(days => n, hours => p.hour)) at time zone 'Europe/Paris' as at) d;
SQL
month=$(q "select (date_trunc('month', now() at time zone 'Europe/Paris') - interval '1 month')::date")

# ask PERSON CALL: the answer of one command, committed
ask() { q "begin; $(as "$1") select $2::text; commit;" | grep '^{' | grep -v '"sub"' | tail -1; }
field() { q "select '$1'::jsonb #>> '{$2}'"; }
# propose SUPPLIER: "statement revision total"
propose() {
  local answer
  answer=$(ask "$owner" "public.session_fee_statement_propose_v1('$ws', '$1', '$month', '$(uid)')")
  echo "$(field "$answer" statement,id) $(field "$answer" statement,revision) $(field "$answer" statement,total_minor)"
}
# invoice SUPPLIER REFERENCE: the supplier's invoice of the same amount, without input tax; its id
invoice() {
  field "$(ask "$owner" "public.save_purchase_draft_v1('$ws', '$(uid)', 0, jsonb_build_object('kind', 'bill', 'supplier_id', '$1',
    'original_reference', '$2', 'original_date', current_date, 'payer_kind', 'unpaid',
    'lines', jsonb_build_array(jsonb_build_object('description', 'Fees', 'gross_cents', 5000))))")" purchase_id
}
confirm() { echo "select public.session_fee_statement_confirm_v1('$ws', '$1', $2, '$(uid)')::text;"; }
link() { echo "select public.session_fee_statement_link_invoice_v1('$ws', '$1', '$2', '$(uid)')::text;"; }
approve() { echo "select public.decide_purchase_v1('$ws', '$1', 1, true, '', '$(uid)')::text;"; }
bill_of() { q "select document_id from public.session_fee_statements where id = '$1'"; }
state_of() { q "select state from public.purchase_documents where id = '$1'"; }
# pay BILL AMOUNT: a payment on the payable of that bill
pay() {
  q "select format('select public.record_supplier_payment_v1(%L, %L, $2, %s, %L, current_date)::text;', workspace_id, id, revision, '$(uid)')
       from public.purchase_obligations where purchase_id = '$1' and creditor_kind = 'supplier'"
}
# owed SUPPLIER: how many payables of that supplier are not given back by a credit, and what they come to; a payment does not count
owed() {
  q "select count(*) || ' ' || coalesce(sum(x.due), 0)
       from (select o.amount_cents - coalesce((select sum(a.amount_cents) from public.purchase_settlement_allocations a
                                                where a.obligation_id = o.id and a.kind = 'credit'), 0) as due
               from public.purchase_obligations o where o.workspace_id = '$ws' and o.creditor_supplier_id = '$1') x
      where x.due > 0"
}
# withdrawn BILL: the invoice an approved bill gave way to, or none
withdrawn() { q "select coalesce((select gives_way_to::text from public.purchase_documents where original_document_id = '$1' and gives_way_to is not null), 'none')"; }

wait_marker() {
  local i=0
  while (( i < 100 )); do [[ -e "$1" ]] && return 0; sleep 0.1; ((i+=1)); done
  echo "::error::holder did not take its lock" >&2; return 1
}
wait_lock() {
  local i=0 result
  while (( i < 100 )); do
    result=$(q "select count(*) from pg_stat_activity where application_name = '$1' and wait_event_type = 'Lock'")
    [[ "$result" != 0 ]] && return 0
    sleep 0.1; ((i+=1))
  done
  echo "::error::contender did not wait on a lock: $1" >&2; return 1
}
# hold NAME STATEMENT: runs it and keeps the transaction open until $scratch/go is there, twenty seconds at most
hold() {
  rm -f "$scratch/ready" "$scratch/go"
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$1.log" 2>&1 <<SQL &
begin;
$2
\! touch '$scratch/ready'
\! i=0; while [ ! -e '$scratch/go' ] && [ \$i -lt 200 ]; do sleep 0.1; i=\$((i+1)); done
commit;
SQL
}
# contend NAME PERSON STATEMENT: runs it as that person, in the background, under a name wait_lock can find
contend() {
  PGAPPNAME="fee-race-$1" psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$1.log" 2>&1 <<SQL &
begin;
$(as "$2")
$3
commit;
SQL
}
# done_ok NAME PID: that process went through
done_ok() { wait "$2" || { echo "::error::$1 failed" >&2; cat "$scratch/$1.log" >&2; exit 1; }; }

read -r emil_statement emil_revision emil_total <<<"$(propose "$emil_supplier")"
read -r noor_statement noor_revision noor_total <<<"$(propose "$noor_supplier")"
read -r iva_statement iva_revision iva_total <<<"$(propose "$iva_supplier")"
expect "the statements are of two hours" "$emil_total $noor_total $iva_total" "5000 5000 5000"

# (C) two people confirm one statement
hold first "$(as "$owner") $(confirm "$emil_statement" "$emil_revision")"; h=$!
wait_marker "$scratch/ready" || { cat "$scratch/first.log" >&2; exit 1; }
contend confirming "$second" "$(confirm "$emil_statement" "$emil_revision")"; c=$!
wait_lock fee-race-confirming || { cat "$scratch/confirming.log" >&2; exit 1; }
touch "$scratch/go"
done_ok first "$h"; done_ok confirming "$c"
bill=$(bill_of "$emil_statement")
grep -q "$bill" "$scratch/confirming.log" || { echo "::error::the second confirmation did not answer the bill of the first" >&2; cat "$scratch/confirming.log" >&2; exit 1; }
expect "one bill was made" "$(q "select count(*) from public.purchase_documents where workspace_id = '$ws' and supplier_id = '$emil_supplier'")" "1"
expect "nothing is owed before the approval" "$(owed "$emil_supplier")" "0 0"
echo "confirming: the second waited and answered the same bill"

# (A) the bill is approved while the invoice is linked
paper=$(invoice "$emil_supplier" EM-1)
hold approval "$(as "$second") $(approve "$bill")"; h=$!
wait_marker "$scratch/ready" || { cat "$scratch/approval.log" >&2; exit 1; }
contend linking "$owner" "$(link "$emil_statement" "$paper")"; l=$!
wait_lock fee-race-linking || { cat "$scratch/linking.log" >&2; exit 1; }
touch "$scratch/go"
done_ok approval "$h"; done_ok linking "$l"
expect "the invoice is the document, the approved bill gave way" "$(bill_of "$emil_statement") $(state_of "$bill") $(withdrawn "$bill")" "$paper approved $paper"
expect "nothing is owed before the invoice is approved" "$(owed "$emil_supplier")" "0 0"
ask "$owner" "public.submit_purchase_v1('$ws', '$paper', 1, '$(uid)')" >/dev/null
ask "$second" "public.decide_purchase_v1('$ws', '$paper', 1, true, '', '$(uid)')" >/dev/null
expect "the fees are owed once" "$(owed "$emil_supplier")" "1 5000"
echo "approval first: the link waited and withdrew the approved bill, and the invoice is what is owed"

# (P) the approved bill is paid in part while the invoice is linked
ask "$owner" "public.session_fee_statement_confirm_v1('$ws', '$iva_statement', $iva_revision, '$(uid)')" >/dev/null
bill=$(bill_of "$iva_statement")
ask "$second" "public.decide_purchase_v1('$ws', '$bill', 1, true, '', '$(uid)')" >/dev/null
expect "the bill is owed" "$(owed "$iva_supplier")" "1 5000"
paper=$(invoice "$iva_supplier" IV-1)
hold payment "$(as "$owner") $(pay "$bill" 1000)"; h=$!
wait_marker "$scratch/ready" || { cat "$scratch/payment.log" >&2; exit 1; }
contend filing "$second" "$(link "$iva_statement" "$paper")"; l=$!
wait_lock fee-race-filing || { cat "$scratch/filing.log" >&2; exit 1; }
touch "$scratch/go"
done_ok payment "$h"; done_ok filing "$l"
expect "the bill with a payment stays the document" "$(bill_of "$iva_statement") $(state_of "$bill") $(withdrawn "$bill")" "$bill approved none"
expect "the invoice is no bill of its own" "$(state_of "$paper")" "cancelled"
expect "the fees are owed once" "$(owed "$iva_supplier")" "1 5000"
echo "payment first: the link waited and filed the invoice with the bill that is being paid"

# (I) the invoice is linked while the bill is approved
ask "$owner" "public.session_fee_statement_confirm_v1('$ws', '$noor_statement', $noor_revision, '$(uid)')" >/dev/null
bill=$(bill_of "$noor_statement")
paper=$(invoice "$noor_supplier" NO-1)
hold link "$(as "$owner") $(link "$noor_statement" "$paper")"; h=$!
wait_marker "$scratch/ready" || { cat "$scratch/link.log" >&2; exit 1; }
contend approving "$second" "$(approve "$bill")"; a=$!
wait_lock fee-race-approving || { cat "$scratch/approving.log" >&2; exit 1; }
touch "$scratch/go"
done_ok link "$h"
wait "$a" && { echo "::error::a withdrawn bill was approved" >&2; exit 1; }
grep -q 'only a purchase awaiting approval is decided' "$scratch/approving.log" || { echo "::error::the approval was not refused as decided" >&2; cat "$scratch/approving.log" >&2; exit 1; }
expect "the invoice is the document" "$(bill_of "$noor_statement") $(state_of "$bill")" "$paper cancelled"
expect "nothing is owed yet" "$(owed "$noor_supplier")" "0 0"
ask "$owner" "public.submit_purchase_v1('$ws', '$paper', 1, '$(uid)')" >/dev/null
ask "$second" "public.decide_purchase_v1('$ws', '$paper', 1, true, '', '$(uid)')" >/dev/null
expect "the fees are owed once" "$(owed "$noor_supplier")" "1 5000"
echo "link first: the approval waited and was refused, and the invoice is what is owed"
