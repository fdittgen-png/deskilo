#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# A part of a refund is paid back by one movement of the bank. Two people who
# give two movements out to one credit note at the same moment both lock the
# credit note; so the second waits for the first and then reads what is left,
# never passes beside it. A single pgTAP transaction cannot show a race, so each
# contender is its own psql process on CI's disposable database.
#   (A) one part of 25.00, two movements of 25.00 that both name it: the first
#       holds it, the second waits and is refused with DKB01;
#   (B) two parts of 25.00, the first movement names one, the second none, as an
#       app of the last release does: it waits, then takes the one still free.
# Afterwards each part is held by one movement and has one link, and the movement
# that lost is still open. A holder that never took its lock or a contender that
# never waited fails the script: nothing here can pass empty. Fresh ids per run;
# invoices cannot be deleted, so the cleanup removes what it can and a failure is
# a warning.
set -euo pipefail
url=${1:?usage: bank_refund_part_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
owner=$(uid); customer=$(uid)
cn1=$(uid); cn2=$(uid); p1=$(uid); p2=$(uid); p3=$(uid)
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  if [[ -n "${ws:-}" ]]; then
    psql "$url" -X -q -v ON_ERROR_STOP=1 >/dev/null 2>&1 <<SQL ||
delete from public.workspaces where id = '$ws';
SQL
      echo "::warning::bank refund part race fixture cleanup failed" >&2
  fi
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
fixture=$(psql "$url" -X -qAt -v ON_ERROR_STOP=1 <<SQL | tail -1
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', u || '@refund-race.test', '', now(), now(), now()
  from unnest(array['$owner','$customer']::uuid[]) u;
begin;
select set_config('request.jwt.claims', '{"sub":"$owner","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select public.create_workspace('Refund race', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null) as ws \gset
reset role;
commit;
update public.workspaces
   set feature_flags = coalesce(feature_flags, '{}'::jsonb)
       || '{"moneyTab": true, "invoicing": true, "bankImport": true, "standaloneInvoicing": true, "invoiceCreditNotes": true}'
 where id = :'ws';
insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (:'ws', '$customer', false, false, 'active', '2026-01-01') returning id as mc \gset
select id as mo from public.members where workspace_id = :'ws' and user_id = '$owner' \gset
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                             member_name, workspace_name, issuer_name, signature, issued_at)
select x.id, :'ws', :'mc', :'mo', x.number, 'Credit', '[]'::jsonb, -10000, 'EUR', 'Synthetic customer', 'Refund race',
       'Synthetic owner', 'sig', '2026-10-01 10:00+00'
  from (values ('$cn1'::uuid, 'CN-1'), ('$cn2'::uuid, 'CN-2')) x(id, number);
insert into public.credit_note_refunds (id, workspace_id, invoice_id, member_id, amount_cents, paid_at, way, status, by_name)
values ('$p1', :'ws', '$cn1', :'mc', 2500, '2026-10-20 10:00+00', 'transfer', 'pending', 'Synthetic owner');
select public.credit_note_refund_apply('$p1');
insert into public.credit_note_refunds (id, workspace_id, invoice_id, member_id, amount_cents, paid_at, way, status, by_name)
values ('$p2', :'ws', '$cn2', :'mc', 2500, '2026-10-20 10:00+00', 'transfer', 'pending', 'Synthetic owner');
select public.credit_note_refund_apply('$p2');
insert into public.credit_note_refunds (id, workspace_id, invoice_id, member_id, amount_cents, paid_at, way, status, by_name)
values ('$p3', :'ws', '$cn2', :'mc', 2500, '2026-10-21 10:00+00', 'transfer', 'pending', 'Synthetic owner');
select public.credit_note_refund_apply('$p3');
insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
values (:'ws', 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('a', 64), '2026-10-01', '2026-10-31') returning id as st \gset
insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date,
                                         amount_cents, currency, transaction_id, reference, line_hash)
select :'st', :'ws', 'FR7630006000011234567890189', x, date '2026-10-20' + x, date '2026-10-20' + x, -2500, 'EUR',
       'RR' || x, 'RR' || x, lpad(x::text, 64, 'a') from generate_series(1, 4) x;
select string_agg(id::text, ' ' order by position) as lines from public.bank_statement_lines where statement_id = :'st' \gset
\echo :ws :lines
SQL
)
read -r ws l1 l2 l3 l4 <<<"$fixture"
for v in "$ws" "$l1" "$l2" "$l3" "$l4"; do
  [[ "$v" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::fixture incomplete: '$fixture'" >&2; exit 1; }
done
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
as_owner="select set_config('request.jwt.claims', '{\"sub\":\"$owner\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"
# named LINE NOTE PART / unnamed LINE NOTE: the movement pays back a refund
named() { echo "$as_owner select 'paid' from (select public.reconcile_bank_line_refund_part_v1('$1', '$2', '$3', '$(uid)')) x;"; }
unnamed() { echo "$as_owner select 'paid' from (select public.reconcile_bank_line_refund_v1('$1', '$2', '$(uid)')) x;"; }
held() { q "select coalesce(refund_id::text, 'open') from public.bank_statement_lines where id = '$1'"; }
links() { q "select count(*) from public.bank_line_links where workspace_id = '$ws' and refund_id = '$1'"; }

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
# race NAME HOLDER-SQL CONTENDER-SQL: the holder commits while the contender waits for it
race() {
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$1-holder" 2>&1 <<SQL &
begin;
$2
reset role;
\! touch '$scratch/$1-ready'
select pg_sleep(4);
commit;
SQL
  local holder=$!
  wait_marker "$scratch/$1-ready"
  PGAPPNAME="refund-race-$1" psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose >"$scratch/$1-contender" 2>&1 <<SQL &
begin;
$3
commit;
SQL
  local contender=$!
  wait_lock "refund-race-$1"
  wait "$holder"
  wait "$contender" || true
  grep -qx paid "$scratch/$1-holder" || { echo "::error::race $1: the holder did not pay" >&2; cat "$scratch/$1-holder" >&2; exit 1; }
}

race A "$(named "$l1" "$cn1" "$p1")" "$(named "$l2" "$cn1" "$p1")"
grep -q DKB01 "$scratch/A-contender" || {
  echo "::error::A: the second movement was not refused as DKB01" >&2; cat "$scratch/A-contender" >&2; exit 1
}
expect "A: the first movement holds the part, the second is open" "$(held "$l1")/$(held "$l2")" "$p1/open"
expect "A: the part has one link" "$(links "$p1")" "1"

race B "$(named "$l3" "$cn2" "$p2")" "$(unnamed "$l4" "$cn2")"
grep -qx paid "$scratch/B-contender" || {
  echo "::error::B: the second movement did not take the free part" >&2; cat "$scratch/B-contender" >&2; exit 1
}
expect "B: each movement holds its own part" "$(held "$l3")/$(held "$l4")" "$p2/$p3"
expect "B: each part has one link" "$(links "$p2")/$(links "$p3")" "1/1"
echo "bank refund part race: a part is paid back by one movement, and the next one takes what is still free"
