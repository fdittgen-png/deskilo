#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Money and entitlement asked for twice at the same moment. One pgTAP transaction cannot show it, so each contender is its
# own psql process on a disposable database: the first is held open until the second waits on a lock, then both end.
#   (O) one repeated expense that came due, confirmed by two sessions: credited once, and the second is told it is decided;
#   (R) a part of a credit note paid back, by request_refund and by settle_credit_invoice, twice under one request id: paid
#       back once, posted once, told once; and by two request ids: twice;
#   (A) an agreement for a repeated expense, (Q) more half days: twice under one request id is one, by two ids two, and
#       without an id the second is refused, because the first still waits.
# pgTAP 1570 holds the same one after the other. Fresh ids per run and the business named by it; its rows stay.
set -euo pipefail
url=${1:?usage: money_twice_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
RUN="$$"
ws=$(uid); owner=$(uid); person=$(uid); member=$(uid)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
psql "$url" -X -q -v ON_ERROR_STOP=1 <<SQL
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', u || '-$RUN@money-twice.test', '', now(), now(), now()
  from unnest(array['$owner','$person']::uuid[]) u;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, street, city, postal_code, vat_regime, vat_id, feature_flags)
values ('$ws', 'Money twice $RUN', 'FR', 'EUR', 'Europe/Paris', '$owner', '1 rue du Pilote', 'Pézenas', '34120', 'vat_registered', 'FR12345678901',
        '{"moneyTab": true, "invoicing": true, "standaloneInvoicing": true, "placeBooking": true, "expenses": true, "scheduledExpenses": true}');
insert into public.members (workspace_id, user_id, is_owner, is_admin, joined_at, overage_policy) values ('$ws', '$owner', true, true, '2026-01-01', 'package');
insert into public.members (id, workspace_id, user_id, subscription_pct, joined_at, customer_capacity) values ('$member', '$ws', '$person', 50, '2026-01-01', 'consumer');
insert into public.vat_rates (workspace_id, label, percent, is_default) values ('$ws', 'Standard', 20, true);
delete from public.validation_policies where workspace_id = '$ws';
SQL
# the words that make the rest of a transaction the one of a person
as() { echo "select set_config('request.jwt.claims', '{\"sub\":\"$1\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"; }
# race NAME PERSON SQL SQL: the first is held open until the second waits on a lock. Their answers are in the scratch folder;
# second_ok says whether the second went through.
race() {
  local name=$1 holder contender i=0 waits=0
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose >"$scratch/$name-first" 2>&1 <<SQL &
begin;
$(as "$2")
$3;
reset role;
\! touch '$scratch/$name-ready'
select 'held' from pg_sleep(2);
commit;
SQL
  holder=$!
  while [[ ! -e "$scratch/$name-ready" ]] && (( i < 100 )); do sleep 0.1; ((i+=1)); done
  [[ -e "$scratch/$name-ready" ]] || { cat "$scratch/$name-first"; echo "::error::$name: the first did not go through"; exit 1; }
  PGAPPNAME="money-twice-$name" psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose >"$scratch/$name-second" 2>&1 <<SQL &
begin;
$(as "$2")
$4;
commit;
SQL
  contender=$!
  i=0
  while (( i < 30 )); do
    waits=$(q "select count(*) from pg_stat_activity where application_name = 'money-twice-$name' and wait_event_type = 'Lock'")
    [[ "$waits" != 0 ]] && break
    sleep 0.05; ((i+=1))
  done
  wait "$holder" || { cat "$scratch/$name-first"; echo "::error::$name: the first failed"; exit 1; }
  wait "$contender" && second_ok=yes || second_ok=no
  overlapped=$([[ "$waits" != 0 ]] && echo waited || echo 'did not wait')
}
refused() { grep -q "ERROR:  $2" "$scratch/$1-second" || { cat "$scratch/$1-second"; echo "::error::$1: the second was refused for another reason than $2" >&2; exit 1; }; }
# what each of the two said as its answer: the lines but the claims and the end of the hold
answer() { grep -v '^{"sub"\|^held$' "$scratch/$1" || true; }

# ── (O) one repeated expense that came due ──
schedule=$(uid); due=$(uid); reason=$(uid)
q "insert into public.expense_schedules (id, workspace_id, member_id, title, amount_cents, starts_on, unit, every, status, next_due)
   values ('$schedule', '$ws', '$member', 'Rent', 5000, '2026-12-01', 'month', 1, 'active', '2027-02-01');
   insert into public.expense_occurrences (id, workspace_id, schedule_id, member_id, due_on, amount_cents, status)
   values ('$due', '$ws', '$schedule', '$member', '2026-12-01', 5000, 'awaiting_member'), ('$reason', '$ws', '$schedule', '$member', '2027-01-01', 5000, 'awaiting_member')"
credited() { q "select (select count(*) || ' of ' || coalesce(sum(amount_cents), 0) from public.ledger_entries where workspace_id = '$ws' and category = 'expense') || ', '
                    || (select count(*) from public.events where workspace_id = '$ws' and type = 'expense') || ' told'"; }
race due "$person" "select public.confirm_expense_occurrence('$due', 5000)" "select public.confirm_expense_occurrence('$due', 5000)"
expect 'O: the expense that came due is credited once' "$(credited)" '1 of 5000, 1 told'
expect 'O: the second waited for the first' "$overlapped, $second_ok" 'waited, no'
refused due DKD01
# another amount asks for a decision: one request, not two
race other "$person" "select public.confirm_expense_occurrence('$reason', 5100, 'dearer')" "select public.confirm_expense_occurrence('$reason', 5100, 'dearer')"
expect 'O: one request for the other amount' "$(credited), $overlapped, $second_ok" '1 of 5000, 2 told, waited, no'
refused other DKD01

# ── (R) a part of a credit note paid back ──
credit_note() { # a paid invoice of 200.00 and its credit note of 100.00; answers the credit note's id
  local paid note
  paid=$(uid); note=$(uid)
  psql "$url" -X -q -v ON_ERROR_STOP=1 >/dev/null <<SQL
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name, issuer_name, signature, kind, source, credit_of_invoice_id, issued_at, service_date, due_on)
select x.id::uuid, '$ws', '$member', i.id, x.number, 'Course', '[]', x.cents, 'EUR', 'Client', 'Money twice', 'Owner', 'sig', 'full', 'standalone', x.credits::uuid, now() - x.age, current_date - 2, current_date + 10
  from public.members i, (values ('$paid', 'I-$paid', 20000, null, interval '2 days'), ('$note', 'C-$note', -10000, '$paid', interval '1 day')) x(id, number, cents, credits, age)
 where i.workspace_id = '$ws' and i.user_id = '$owner';
insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution) values ('$ws', '$paid', 20000, 'exact');
SQL
  echo "$note"
}
# the parts, the sum the credit note holds, the postings and the records of it that people are told
back() { q "select (select string_agg(amount_cents::text, '+') from public.credit_note_refunds where invoice_id = '$1') || ' = ' || (select paid_cents from public.invoice_matches where invoice_id = '$1')
                || ', ' || (select count(*) from public.ledger_entries where workspace_id = '$ws' and category = 'refund' and description like 'Refund C-$1%') || ' posted, '
                || (select count(*) from public.events where workspace_id = '$ws' and type in ('refund', 'invoice_payment') and payload ->> 'invoice_id' = '$1') || ' told'"; }
refund() { echo "select public.request_refund('$1', 'back', 3000, null, 'transfer', '$2')"; }
settle() { echo "select public.settle_credit_invoice('$1', 'back', 3000, null, 'transfer', '$2')"; }
for how in refund settle; do
  told=$([[ $how == refund ]] && echo 2 || echo 1)
  note=$(credit_note); id=$(uid)
  race "$how" "$owner" "$($how "$note" "$id")" "$($how "$note" "$id")"
  expect "R: $how twice under one request id pays back 30.00" "$(back "$note")" "3000 = 3000, 1 posted, $told told"
  expect "R: $how: the second waited, and got the first answer" "$overlapped, $second_ok" 'waited, yes'
  note=$(credit_note)
  race "$how-two" "$owner" "$($how "$note" "$(uid)")" "$($how "$note" "$(uid)")"
  expect "R: $how by two request ids pays back twice" "$(back "$note"), $second_ok" "3000+3000 = 6000, 2 posted, $((told * 2)) told, yes"
done

# ── (A) an agreement for a repeated expense ──
agree() { echo "select public.create_expense_schedule('$ws', '$1', 5000, '2026-12-01', 'month'${2:+, p_request_id => '$2'})"; }
agreed() { q "select (select count(*) from public.expense_schedules where workspace_id = '$ws' and title = '$1') || ' agreed, ' || (select count(*) from public.events where workspace_id = '$ws' and type = 'expense_schedule' and payload ->> 'title' = '$1') || ' told'"; }
id=$(uid)
race agree "$person" "$(agree Parking "$id")" "$(agree Parking "$id")"
expect 'A: twice under one request id is one agreement' "$(agreed Parking), $overlapped, $second_ok" '1 agreed, 1 told, waited, yes'
expect 'A: and the second names it' "$(answer agree-second)" "$(answer agree-first)"
race agree-two "$person" "$(agree Locker "$(uid)")" "$(agree Locker "$(uid)")"
expect 'A: two request ids are two' "$(agreed Locker), $second_ok" '2 agreed, 2 told, yes'
race agree-none "$person" "$(agree Phone)" "$(agree Phone)"
expect 'A: without an id the second is refused, for the first still waits' "$(agreed Phone), $overlapped, $second_ok" '1 agreed, 1 told, waited, no'
refused agree-none DK409

# ── (Q) more half days ──
more() { echo "select public.request_quota_extension('$ws', '$1', 4${2:+, '$2'})"; }
asked() { q "select count(*) from public.events where workspace_id = '$ws' and type = 'quota' and payload ->> 'period' = '$1'"; }
id=$(uid)
race more "$person" "$(more 2026-10 "$id")" "$(more 2026-10 "$id")"
expect 'Q: twice under one request id is one request' "$(asked 2026-10), $overlapped, $second_ok" '1, waited, yes'
expect 'Q: and the second names it' "$(answer more-second)" "$(answer more-first)"
race more-two "$person" "$(more 2026-11 "$(uid)")" "$(more 2026-11 "$(uid)")"
expect 'Q: two request ids are two' "$(asked 2026-11), $second_ok" '2, yes'
race more-none "$person" "$(more 2026-12)" "$(more 2026-12)"
expect 'Q: without an id the second is refused, for the first still waits' "$(asked 2026-12), $overlapped, $second_ok" '1, waited, no'
refused more-none DK409
echo "money twice race: one expense confirmed, two payouts, one agreement and one request for half days, each sent by two sessions at once"
