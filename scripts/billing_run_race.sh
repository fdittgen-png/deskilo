#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Two runs of the invoices a business has issued by itself, at the same moment: the app starts one for the business while the
# night run is on it. The holder issues the month and keeps its transaction open; the contender WAITS for the lock every
# invoice of the business takes, then finds the invoice and issues none. Exactly one invoice is there and nothing stands in
# the list of what was not issued. A holder that issued nothing, or a contender that never waited, fails the script: nothing
# here can pass empty. Then the last month of somebody who left: the run issues their use and holds, a person issues the same
# month by hand, waits, and is told it is invoiced already. Then a change of a member's terms that is due while somebody else
# holds the member: the run that is not given the row in time leaves the change planned and invoices nothing, and the next one
# makes the change and the invoice. A single pgTAP transaction cannot show a race, so each run is its own psql process on CI's disposable
# database. Fresh ids per run; the cleanup removes the business.
set -euo pipefail
url=${1:?usage: billing_run_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
owner=$(uid)
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  if [[ -n "${ws:-}" ]]; then
    psql "$url" -X -q -v ON_ERROR_STOP=1 >/dev/null 2>&1 <<SQL ||
delete from public.workspaces where id = '$ws';
SQL
      echo "::warning::billing run race fixture cleanup failed" >&2
  fi
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
as_owner="select set_config('request.jwt.claims', '{\"sub\":\"$owner\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"
ws=$(psql "$url" -X -qAt -v ON_ERROR_STOP=1 <<SQL | tail -1
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('$owner', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$owner@billing-race.test', '', now(), now(), now());
update public.profiles set first_name = 'Synthetic', last_name = 'Owner', country_code = 'FR', street = '2 Synthetic Street',
       city = 'Capital', postal_code = '1000' where id = '$owner';
begin;
select set_config('request.jwt.claims', '{"sub":"$owner","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select public.create_workspace('Billing run race', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null) as ws \gset
reset role;
commit;
update public.workspaces
   set feature_flags = coalesce(feature_flags, '{}'::jsonb)
         || '{"invoicing": true, "moneyTab": true, "subscriptionInvoices": true, "usageInvoices": true}',
       billing_rules = coalesce(billing_rules, '{}'::jsonb) || '{"subscription_advance_days": 0, "usage_auto": false}',
       street = '1 Synthetic Street', city = 'Capital', postal_code = '1000',
       vat_regime = 'vat_registered', vat_id = 'FR123456789', legal_id = 'REG-FR'
 where id = :'ws';
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now() where id = :'ws';
insert into public.vat_rates (workspace_id, label, percent, category, is_default, group_key)
select :'ws', 'Standard', 20, 'S', true, 'standard'
 where not exists (select 1 from public.vat_rates where workspace_id = :'ws' and is_default);
delete from public.fee_bands where workspace_id = :'ws';
insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents) values (:'ws', 0, 100, 4000, 1000);
update public.members set joined_at = now() - interval '1 year', subscription_pct = 100 where workspace_id = :'ws';
delete from public.member_term_changes where workspace_id = :'ws';
-- the nights since are left out: the month that has begun is due
insert into public.billing_runs (workspace_id, looked_through, started_on, advance_days)
values (:'ws', public.workspace_today(:'ws') - 40, public.workspace_today(:'ws') - 40, 0)
on conflict (workspace_id) do update set looked_through = excluded.looked_through;
\echo :ws
SQL
)
[[ "$ws" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::fixture incomplete: '$ws'" >&2; exit 1; }
invoices() { q "select count(*) from public.invoices where workspace_id = '$ws' and kind = 'subscription'"; }
refusals() { q "select coalesce(string_agg(code || ' ' || detail, ', '), 'none') from public.billing_refusals where workspace_id = '$ws'"; }
expect "the fixture: no invoice yet" "$(invoices)" "0"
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

# the night run issues and holds; the app of the owner starts the same run and waits
psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/holder" 2>&1 <<SQL &
begin;
select 'issued ' || public.sweep_billing_invoices('$ws');
\! touch '$scratch/ready'
select pg_sleep(5);
commit;
SQL
holder=$!
wait_marker "$scratch/ready"
PGAPPNAME="billing-run-race" psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/contender" 2>&1 <<SQL &
begin;
$as_owner
select 'issued ' || public.sweep_billing_invoices('$ws');
commit;
SQL
contender=$!
wait_lock "billing-run-race"
wait "$holder" || { echo "::error::the first run failed" >&2; cat "$scratch/holder" >&2; exit 1; }
wait "$contender" || { echo "::error::the second run failed" >&2; cat "$scratch/contender" >&2; exit 1; }
expect "the first run issued the month" "$(grep '^issued ' "$scratch/holder")" "issued 1"
expect "the second run found it and issued none" "$(grep '^issued ' "$scratch/contender")" "issued 0"
expect "one invoice, and nothing that was not issued" "$(invoices)/$(refusals)" "1/none"

# somebody who left on the last day of the last month, with use in it
left=$(uid)
left_member=$(psql "$url" -X -qAt -v ON_ERROR_STOP=1 <<SQL | tail -1
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('$left', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$left@billing-race.test', '', now(), now(), now());
update public.profiles set first_name = 'Synthetic', last_name = 'Leaver', country_code = 'FR', street = '3 Synthetic Street',
       city = 'Capital', postal_code = '1000', legal_id = 'REG-CUSTOMER' where id = '$left';
insert into public.members (workspace_id, user_id, status, subscription_pct, overage_policy, joined_at, customer_capacity)
values ('$ws', '$left', 'active', 100, 'blocked', now() - interval '1 year', 'business') returning id as member \gset
select date_trunc('month', public.workspace_today('$ws'))::date - 1 as last_day \gset
insert into public.ledger_entries (workspace_id, member_id, kind, category, description, amount_cents, period, vat_percent)
values ('$ws', :'member', 'charge', 'service', 'Synthetic use', 1500, to_char(:'last_day'::date, 'YYYY-MM'), 20);
begin;
select set_config('deskilo.term_change_applying', 'on', true);
insert into public.member_term_changes (workspace_id, member_id, kind, from_status, to_status, due_on, applied_on, state, source)
values ('$ws', :'member', 'status', 'active', 'exited', :'last_day', :'last_day', 'applied', 'immediate');
update public.members set status = 'exited' where id = :'member';
commit;
update public.workspaces set billing_rules = billing_rules || '{"usage_auto": true}' where id = '$ws';
\echo :member
SQL
)
[[ "$left_member" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::fixture of who left incomplete: '$left_member'" >&2; exit 1; }
rm -f "$scratch/ready"
psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/holder" 2>&1 <<SQL &
begin;
select 'issued ' || public.sweep_billing_invoices('$ws');
\! touch '$scratch/ready'
select pg_sleep(5);
commit;
SQL
holder=$!
wait_marker "$scratch/ready"
# the refusal is what is looked for here: it is printed by its code and does not end this process
# the month is read before the session takes the role of the owner: workspace_today is a helper of the server
last_month=$(q "select to_char(date_trunc('month', public.workspace_today('$ws'))::date - 1, 'YYYY-MM')")
PGAPPNAME="last-month-race" psql "$url" -X -qAt -v ON_ERROR_STOP=0 -v VERBOSITY=sqlstate >"$scratch/contender" 2>&1 <<SQL &
begin;
$as_owner
select 'by hand ' || public.create_invoice('$ws', '$left_member', '$last_month', null, false, 'usage');
commit;
SQL
contender=$!
wait_lock "last-month-race" || { cat "$scratch/contender" >&2; exit 1; }
wait "$holder" || { echo "::error::the run for who left failed" >&2; cat "$scratch/holder" >&2; exit 1; }
wait "$contender" || true
expect "the run issued the last month of who left" "$(grep '^issued ' "$scratch/holder")" "issued 1"
expect "whoever issues it by hand is told it is invoiced" "$(grep -o 'DKI07\|by hand' "$scratch/contender")" "DKI07"
expect "one invoice of that month" "$(q "select count(*) || ' ' || sum(total_cents) from public.invoices where member_id = '$left_member'")" "1 1500"
expect "and nothing that was not issued" "$(refusals)" "none"

# a member whose share changes this month; the month that has begun is due for them
changing=$(uid)
changing_member=$(psql "$url" -X -qAt -v ON_ERROR_STOP=1 <<SQL | tail -1
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('$changing', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$changing@billing-race.test', '', now(), now(), now());
update public.profiles set first_name = 'Synthetic', last_name = 'Changer', country_code = 'FR', street = '4 Synthetic Street',
       city = 'Capital', postal_code = '1000', legal_id = 'REG-CUSTOMER' where id = '$changing';
insert into public.members (workspace_id, user_id, status, subscription_pct, overage_policy, joined_at, customer_capacity)
values ('$ws', '$changing', 'active', 100, 'blocked', now() - interval '1 year', 'business') returning id as member \gset
delete from public.member_term_changes where member_id = :'member';
insert into public.member_term_changes (workspace_id, member_id, kind, to_pct, due_on, state, source)
values ('$ws', :'member', 'share', 50, date_trunc('month', public.workspace_today('$ws'))::date, 'scheduled', 'scheduled');
update public.billing_runs set looked_through = public.workspace_today('$ws') - 40 where workspace_id = '$ws';
\echo :member
SQL
)
[[ "$changing_member" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::fixture of who changes incomplete: '$changing_member'" >&2; exit 1; }
change() {
  q "select c.state || ' ' || m.subscription_pct || ' ' || (select count(*) from public.invoices i where i.member_id = m.id)
       from public.members m join public.member_term_changes c on c.member_id = m.id where m.id = '$changing_member'"
}
expect "the fixture: a change that is due, and no invoice" "$(change)" "scheduled 100 0"
rm -f "$scratch/ready"
psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/holder" 2>&1 <<SQL &
begin;
select 'held ' || count(*) from (select 1 from public.members where id = '$changing_member' for update) m;
\! touch '$scratch/ready'
select pg_sleep(8);
commit;
SQL
holder=$!
wait_marker "$scratch/ready"
q "set lock_timeout = '500ms'; select public.apply_due_member_term_changes();" >/dev/null
expect "the run over every business leaves the change planned" "$(change)" "scheduled 100 0"
issued=$(q "set lock_timeout = '500ms'; select 'issued ' || public.sweep_billing_invoices('$ws');" | tail -1)
expect "the run that makes the invoices makes none before the change" "$issued/$(change)" "issued 0/scheduled 100 0"
expect "while the member was held all the time" "$(q "select count(*) from pg_stat_activity where query like 'select pg_sleep(8)%' and state = 'active'")" "1"
wait "$holder" || { echo "::error::who held the member failed" >&2; cat "$scratch/holder" >&2; exit 1; }
expect "the next run makes the change and the invoice" "$(q "select 'issued ' || public.sweep_billing_invoices('$ws')")/$(change)" "issued 1/applied 50 1"
expect "and meeting it was no failure" "$(refusals)" "none"
echo "billing run race: the second waits for the first, nobody is invoiced twice, also after they left, and none before a change that waits"
