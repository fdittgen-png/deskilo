#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Two runs of the invoices a business has issued by itself, at the same moment: the app starts one for the business while the
# night run is on it. The holder issues the month and keeps its transaction open; the contender WAITS for the lock every
# invoice of the business takes, then finds the invoice and issues none. Exactly one invoice is there and nothing stands in
# the list of what was not issued. A holder that issued nothing, or a contender that never waited, fails the script: nothing
# here can pass empty. A single pgTAP transaction cannot show a race, so each run is its own psql process on CI's disposable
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
echo "billing run race: the second run waits for the first and issues no invoice twice"
