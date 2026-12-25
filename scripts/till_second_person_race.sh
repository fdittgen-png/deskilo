#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# A second person at the till, asked for once more than 5.00 is given back for one sale (1372), with two tills at once.
# The business is a live one: on the practice side its owner decides alone. (A) One refund of 10.00 with one approval is
# sent by two connections: the holder keeps its transaction open, the contender WAITS and then answers as done; the money
# is given back once and the approval is used once. (B) Two
# corrections of another sale give back 3.00 each, at once: the holder stays under the limit, the contender WAITS (the
# refunds of one sale wait for each other) and is then refused (DKL24), because 6.00 are above it. A holder that never
# took its lock, or a contender that never waited, fails the script. Fresh ids per run; the cleanup removes the business.
set -euo pipefail
url=${1:?usage: till_second_person_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
owner=$(uid)
second=$(uid)
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  if [[ -n "${ws:-}" ]]; then
    psql "$url" -X -q -v ON_ERROR_STOP=1 >/dev/null 2>&1 <<SQL ||
delete from public.workspaces where id = '$ws';
SQL
      echo "::warning::till second person race fixture cleanup failed" >&2
  fi
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
as_owner="select set_config('request.jwt.claims', '{\"sub\":\"$owner\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"
fixture=$(psql "$url" -X -qAt -v ON_ERROR_STOP=1 <<SQL | tail -1
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select u.id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', u.id || '@second-race.test', '', now(), now(), now()
  from (values ('$owner'::uuid), ('$second'::uuid)) u(id);
begin;
$as_owner
select public.create_workspace('Second person race', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null) as ws \gset
reset role;
commit;
update public.workspaces
   set feature_flags = coalesce(feature_flags, '{}'::jsonb)
         || '{"invoicing": true, "standaloneInvoicing": true, "services": true, "counterReceipts": true}',
       vat_regime = 'vat_registered', environment = 'prod'
 where id = :'ws';
insert into public.members (workspace_id, user_id, is_owner, is_admin, co_owner, status) values (:'ws', '$second', false, false, 'active', 'active') returning id as approver \gset
insert into public.account_badge_pins (user_id, pin_hash) values ('$second', extensions.crypt('482615', extensions.gen_salt('bf', 4)));
insert into public.vat_rates (workspace_id, label, percent, category, is_default, group_key)
select :'ws', 'Standard', 20, 'S', true, 'standard'
 where not exists (select 1 from public.vat_rates where workspace_id = :'ws' and is_default);
insert into public.setting_values (scope, workspace_id, key, value) values
  ('workspace', :'ws', 'counter.fiscal_obligation', '"none"'::jsonb),
  ('workspace', :'ws', 'counter.refund_second_person', '"above"'::jsonb),
  ('workspace', :'ws', 'counter.refund_second_person_limit_minor', '500'::jsonb);
begin;
$as_owner
select public.counter_receipt_draft_v1(:'ws', gen_random_uuid(), null, null, jsonb_build_object('source_ref', 'race-1', 'lines',
  jsonb_build_array(jsonb_build_object('description', 'Item', 'quantity', '2', 'unit_price', '10.00', 'supply', 'general',
    'unit', '{"code": "unit", "label": "unit", "un_ece_code": "C62"}'::jsonb)))) as d1 \gset
select public.counter_receipt_draft_v1(:'ws', gen_random_uuid(), null, null, jsonb_build_object('source_ref', 'race-2', 'lines',
  jsonb_build_array(jsonb_build_object('description', 'Item', 'quantity', '2', 'unit_price', '10.00', 'supply', 'general',
    'unit', '{"code": "unit", "label": "unit", "un_ece_code": "C62"}'::jsonb)))) as d2 \gset
select :'d1'::jsonb ->> 'receipt_id' as one \gset
select :'d2'::jsonb ->> 'receipt_id' as two \gset
select public.counter_receipt_finalize_v1(:'ws', gen_random_uuid(), :'one', (:'d1'::jsonb ->> 'revision')::int, '[{"kind": "cash", "amount_minor": 2000}]'::jsonb);
select public.counter_receipt_finalize_v1(:'ws', gen_random_uuid(), :'two', (:'d2'::jsonb ->> 'revision')::int, '[{"kind": "cash", "amount_minor": 2000}]'::jsonb);
reset role;
commit;
select id as line_one from public.counter_receipt_lines where receipt_id = :'one' and line_no = 1 \gset
select id as line_two from public.counter_receipt_lines where receipt_id = :'two' and line_no = 1 \gset
begin;
$as_owner
select public.counter_receipt_correct_v1(:'ws', gen_random_uuid(), :'one', jsonb_build_object('lines',
  jsonb_build_array(jsonb_build_object('corrects_line_id', :'line_one', 'quantity', '1')))) ->> 'receipt_id' as c1 \gset
select public.counter_receipt_correct_v1(:'ws', gen_random_uuid(), :'two', jsonb_build_object('lines',
  jsonb_build_array(jsonb_build_object('corrects_line_id', :'line_two', 'quantity', '1')))) ->> 'receipt_id' as c2 \gset
select public.counter_receipt_correct_v1(:'ws', gen_random_uuid(), :'two', jsonb_build_object('lines',
  jsonb_build_array(jsonb_build_object('corrects_line_id', :'line_two', 'quantity', '1')))) ->> 'receipt_id' as c3 \gset
reset role;
commit;
\echo :ws :approver :c1 :c2 :c3
SQL
)
read -r ws approver c1 c2 c3 <<<"$fixture"
for v in "$ws" "$approver" "$c1" "$c2" "$c3"; do
  [[ "$v" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::fixture incomplete: '$fixture'" >&2; exit 1; }
done
request=$(uid)
approval=$(psql "$url" -X -qAt -v ON_ERROR_STOP=1 <<SQL | tail -1
begin;
$as_owner
select public.counter_second_person_approve_v1('$ws', '$request', 'refund', '$c1', 1000, '$approver', '482615') ->> 'approval_id';
commit;
SQL
)
[[ "$approval" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::no approval: '$approval'" >&2; exit 1; }
# refund REQUEST CORRECTION AMOUNT APPROVAL: money given back; what it says is whether it was done before
refund() {
  echo "$as_owner select 'replayed ' || (public.counter_refund_v1('$ws', '$1', '$2', '[{\"kind\": \"other\", \"amount_minor\": $3}]'::jsonb, $4) ->> 'replayed');"
}
given_back() { q "select coalesce(sum(amount_minor), 0)::int from public.counter_refunds where workspace_id = '$ws' and receipt_id in ($1)"; }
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

# race NAME HOLDER CONTENDER: the holder keeps its transaction open until the contender waits for it
race() {
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/holder_$1" 2>&1 <<SQL &
begin;
$2
reset role;
\! touch '$scratch/ready_$1'
select pg_sleep(5);
commit;
SQL
  local holder=$!
  wait_marker "$scratch/ready_$1"
  PGAPPNAME="till-second-person-race-$1" psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/contender_$1" 2>&1 <<SQL &
\set VERBOSITY verbose
begin;
$3
commit;
SQL
  local contender=$!
  wait_lock "till-second-person-race-$1"
  wait "$holder"
  wait "$contender" || true
}

# (A) one approval, one request, two connections
race a "$(refund "$request" "$c1" 1000 "'$approval'")" "$(refund "$request" "$c1" 1000 "'$approval'")"
grep -qx "replayed false" "$scratch/holder_a" || { echo "::error::the holder did not give the money back" >&2; cat "$scratch/holder_a" >&2; exit 1; }
grep -qx "replayed true" "$scratch/contender_a" || { echo "::error::the contender did not answer as done" >&2; cat "$scratch/contender_a" >&2; exit 1; }
expect "one approval gives the money back once" "$(given_back "'$c1'")" "1000"
expect "the approval was asked for and is used" "$(q "select (a.used_at is not null)::text || ' ' || count(f.id) from public.counter_second_person_approvals a left join public.counter_refunds f on f.receipt_id = a.receipt_id and f.approved_by_member_id = a.approver_member_id where a.id = '$approval' group by a.used_at")" "true 1"

# (B) two corrections of one sale, each under the limit
race b "$(refund "$(uid)" "$c2" 300 null)" "$(refund "$(uid)" "$c3" 300 null)"
grep -qx "replayed false" "$scratch/holder_b" || { echo "::error::the holder did not give the money back" >&2; cat "$scratch/holder_b" >&2; exit 1; }
grep -q "DKL24" "$scratch/contender_b" || { echo "::error::the contender was not asked for a second person" >&2; cat "$scratch/contender_b" >&2; exit 1; }
expect "two refunds at once do not both stay under the limit" "$(given_back "'$c2', '$c3'")" "300"
echo "till second person race: ok"
