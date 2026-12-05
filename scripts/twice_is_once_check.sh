#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# #4674 (from #4492 row 5, the probe of #4668) -- the same request twice is one act, and a save rests on what was read.
# 1087 gives the four commands a request identity (`*_once`) and the billing rules a save over what was read
# (`set_billing_rules_v2`); this check runs them as the app sends them, committed, on CI's replayed database:
#   (G1) a carnet sold twice (`sell_credit_once`)          (G2) a package bought twice (`buy_package_once`)
#   (G3) an expense filed twice (`submit_expense_once`)    (G4) an expense distributed twice (`distribute_expense_once`)
#   (G5) the billing rules saved from what was read before another save (`set_billing_rules_v2`)
# G1-G4 send one command twice under ONE request id, exactly as a retry after a lost answer would: the second answer
# names the first's result and nothing is added; the first must have added something, so nothing here passes empty.
# G5: B saves over what both read, then A saves from the same read: A is refused DK409 and B's change stands.
# One connection is enough: none of these needs two sessions to go wrong (pgTAP 688 holds the same in one
# transaction). Fresh ids per run; removing the business only warns, the database is disposable.
set -uo pipefail
url=${1:?usage: twice_is_once_check.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
ws=$(uid); owner=$(uid); client=$(uid)
failed=0
cleanup() {
  local original_status=$?
  psql "$url" -X -q -v ON_ERROR_STOP=1 -c "delete from public.workspaces where id = '$ws'" >/dev/null 2>&1 ||
    echo "::warning::twice-is-once fixture cleanup failed" >&2
  exit "$original_status"
}
trap cleanup EXIT
# VERBOSITY verbose puts the SQLSTATE on the error line: "ERROR:  DK409: ..."
sql() { psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose -c "$1" 2>&1; }
as_owner="select set_config('request.jwt.claims', '{\"sub\":\"$owner\",\"role\":\"authenticated\"}', true); set local role authenticated;"
# act SQL: the command's answer as the owner, or the line of its refusal (never the context line under it)
act() {
  local out
  out=$(sql "$as_owner $1")
  if grep -q 'ERROR' <<<"$out"; then grep -m1 'ERROR' <<<"$out"; else tail -1 <<<"$out"; fi
}
pass() { echo "PASS $1: $2"; }
fail() { echo "FAIL $1: $2"; echo "::error::twice-is-once $1: $2"; failed=1; }
psql "$url" -X -q -v ON_ERROR_STOP=1 <<SQL || { echo "::error::the check's business could not be built" >&2; exit 1; }
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', u || '@twice-check.test', '', now(), now(), now()
  from unnest(array['$owner','$client']::uuid[]) u;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, street, city, postal_code, vat_regime, vat_id, feature_flags)
values ('$ws', 'Twice check', 'FR', 'EUR', 'Europe/Paris', '$owner', '1 rue du Pilote', 'Pézenas', '34120', 'vat_registered', 'FR12345678901',
        '{"moneyTab": true, "invoicing": true, "carnets": true, "placeBooking": true, "expenseRepartition": true, "expenses": true}');
insert into public.members (workspace_id, user_id, is_owner, is_admin, joined_at, overage_policy) values ('$ws', '$owner', true, true, '2026-01-01', 'package');
insert into public.members (workspace_id, user_id, subscription_pct, joined_at, customer_capacity) values ('$ws', '$client', 1, '2026-01-01', 'consumer');
insert into public.vat_rates (workspace_id, label, percent, is_default) values ('$ws', 'Standard', 20, true);
insert into public.packages (workspace_id, name, days, price_cents) values ('$ws', 'Check pack', 5, 5000);
insert into public.credit_products (workspace_id, name, half_days, price_cents) values ('$ws', 'Check carnet', 10, 9000);
delete from public.validation_policies where workspace_id = '$ws';
SQL
member=$(sql "select id from public.members where workspace_id = '$ws' and user_id = '$client'")
pack=$(sql "select id from public.packages where workspace_id = '$ws'")
carnet=$(sql "select id from public.credit_products where workspace_id = '$ws'")
# twice CASE COMMAND COUNT_SQL WHAT: COMMAND (:req stands for its request id) twice under one id; COUNT_SQL moves once
twice() {
  local req first second before middle after
  req=$(uid)
  before=$(sql "$3")
  first=$(act "${2//:req/$req}"); middle=$(sql "$3")
  second=$(act "${2//:req/$req}"); after=$(sql "$3")
  if grep -q 'ERROR' <<<"$first"; then
    fail "$1" "the first request was refused: $first"
  elif [[ "$middle" == "$before" ]]; then
    fail "$1" "the first request added nothing; $4: $before -> $middle"
  elif grep -q 'ERROR' <<<"$second"; then
    fail "$1" "the same request again was refused ($second)"
  elif [[ "$(sql "select ('$second'::jsonb - 'replayed')::text")" != "$(sql "select '$first'::jsonb::text")" ]]; then
    fail "$1" "the same request again answered another result: $first then $second"
  elif [[ "$after" != "$middle" ]]; then
    fail "$1" "the same request again added to what the first did; $4: $before -> $middle -> $after"
  else
    pass "$1" "the same request again answered the first's result; $4: $before -> $middle -> $after"
  fi
}
twice G1 "select public.sell_credit_once('$ws', '$member', '$carnet', ':req');" \
  "select (select count(*) from public.member_credits where workspace_id = '$ws') || ' carnets, ' || (select count(*) from public.ledger_entries where workspace_id = '$ws' and member_id = '$member') || ' charges'" \
  "carnets and charges of the customer"
twice G2 "select public.buy_package_once('$ws', '$pack', ':req');" \
  "select (select count(*) from public.quota_extensions where workspace_id = '$ws') || ' extensions, ' || (select count(*) from public.ledger_entries l join public.members m on m.id = l.member_id where l.workspace_id = '$ws' and m.user_id = '$owner' and l.category = 'package') || ' charges'" \
  "quota extensions and charges of the buyer"
twice G3 "select public.submit_expense_once('$ws', 1250, 'supplies', ':req', 'check: the same expense');" \
  "select count(*) || ' expenses awaiting a decision' from public.events where workspace_id = '$ws' and type = 'expense'" \
  "expense requests"
twice G4 "select public.distribute_expense_once('$ws', 'Check share', 2000, 'custom', '2026-11', jsonb_build_array(jsonb_build_object('member_id', '$member', 'amount_cents', 2000)), ':req');" \
  "select (select count(*) from public.expense_repartitions where workspace_id = '$ws') || ' distributions, ' || (select count(*) from public.ledger_entries where workspace_id = '$ws' and description = 'Check share') || ' charges'" \
  "distributions and charges"
# (G5) A and B read the same rules; B saves its change, then A saves its own from what it read
read='{"subscription_auto": true, "usage_auto": true}'
b=$(act "select public.set_billing_rules_v2('$ws', '$read', '{\"subscription_auto\": false, \"usage_auto\": true}') ->> 'status';")
a=$(act "select public.set_billing_rules_v2('$ws', '$read', '{\"subscription_auto\": true, \"usage_auto\": false}') ->> 'status';")
kept=$(sql "select coalesce(billing_rules ->> 'subscription_auto', '-') || ' ' || coalesce(billing_rules ->> 'usage_auto', '-') from public.workspaces where id = '$ws'")
if [[ "$b" != saved ]]; then
  fail G5 "the first save was not saved: $b"
elif ! grep -q 'DK409' <<<"$a"; then
  fail G5 "the save from stale rules was not refused DK409: $a (kept: $kept)"
elif [[ "$kept" != 'false true' ]]; then
  fail G5 "the other person's change does not stand (kept: $kept)"
else
  pass G5 "the save from stale rules was refused DK409 and the other person's change stands (kept: $kept)"
fi
[[ $failed == 0 ]] || exit 1
echo "twice-is-once check: five cases hold"
