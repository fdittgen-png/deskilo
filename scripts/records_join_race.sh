#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Two records of a person joined from two connections at the same moment, or joined while something is written for the record
# that goes. The pgTAP files 1439_records_join run in one transaction and cannot show it; here each side is its own psql
# process on CI's disposable database.
#   (A) the record is joined into two others at once: the second one WAITS, then is told that it is joined. The same request
#       sent twice WAITS and gets the first answer;
#   (B) A into B while B goes into A: the second one WAITS, then is told so;
#   (C) an invoice is written for the record that goes. While the joining is open it WAITS and is refused; written first, the
#       joining WAITS and the statement of the record that stays holds the invoice;
#   (D) the desk books a class for the record that goes. While the joining is open the booking WAITS and is refused; booked
#       first, the joining WAITS, is told that the record changed, and asked again it moves the class;
#   (E) a separating and a joining of one pair, and two separatings: the second one WAITS and is told what happened.
# (C) and (D) are run once more with the trigger member_not_joined switched off for the two tables: then the row is written for
# the record that went. That shows that the two sides really meet, and that nothing but the trigger keeps them apart.
# A holder that never took its lock, a contender that never waited, a deadlock or a call of more than 30 s fails the script:
# nothing here can pass empty. Fresh ids per run; the database is disposable, so nothing is cleaned up.
set -euo pipefail
url=${1:?usage: records_join_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
ws=$(uid); owner=$(uid); boss=$(uid); service=$(uid); room=$(uid); teacher=$(uid)
early=$(uid); late=$(uid); bare=$(uid)
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
as_owner="select set_config('request.jwt.claims', '{\"sub\":\"$owner\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"
psql "$url" -X -q -v ON_ERROR_STOP=1 >/dev/null <<SQL
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('$owner', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$owner@join-race.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
values ('$ws', 'Join race', 'FR', 'EUR', 'Europe/Paris', '$owner',
        '{"billingCustomers": true, "invoicing": true, "standaloneInvoicing": true, "services": true, "sessions": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values ('$boss', '$ws', '$owner', true, true, 'active');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery)
values ('$service', '$ws', 'Yin yoga', 0, 60, 'class', 12, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values ('$room', '$ws', 'Studio', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values ('$teacher', '$ws', 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values ('$ws', '$teacher', '$service');
-- classes without a price: what a booking owes has its own race
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
select id::uuid, '$ws', '$service', '$teacher', '$room', date_trunc('day', now()) + make_interval(days => 3, hours => h),
       date_trunc('day', now()) + make_interval(days => 3, hours => h + 1), 12, 'single', 'scheduled'
  from (values ('$early', 9), ('$late', 11), ('$bare', 13)) v(id, h);
SQL

# invoice MEMBER CENTS: the statement that writes an invoice for the record, the row every command of an invoice ends in.
invoice() {
  echo "insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
          workspace_name, issuer_name, signature) values ('$ws', '$1', '$boss', 'R-$(uid)', 'Goods', '[]', $2, 'EUR', 'Sophie', 'Join race', 'Owner', 'sig');"
}
# customer CENTS: a new customer with one invoice; its id.
customer() {
  local id; id=$(uid)
  q "insert into public.members (id, workspace_id, status) values ('$id', '$ws', 'customer');
     insert into public.billing_parties (member_id, workspace_id, first_name, last_name, country_code) values ('$id', '$ws', 'Sophie', 'Martin', 'FR');
     $(invoice "$id" "$1")" >/dev/null
  echo "$id"
}
# answer SQL: the last line the owner gets for it.
answer() { q "begin; $as_owner $1 commit;" | tail -1; }
revision() { answer "select public.records_join_preview_v1('$ws', '$1', '$2') -> 'one_stays' ->> 'revision';"; }
# joining STAYS GOES REVISION [REQUEST]: the call of the owner, as text.
joining() { echo "$as_owner select public.records_join_v1('$ws', '$1', '$2', '$3', '${4:-$(uid)}')::text;"; }
separating() { echo "$as_owner select public.records_separate_v1('$ws', '$1', '$(uid)')::text;"; }
booking() { echo "$as_owner select public.book_session_once('$ws', '$(uid)', '$1', '$2')::text;"; }
open_joining() { q "select id from public.record_joinings where goes_id = '$1' and separated_at is null"; }
into() { q "select coalesce(joined_into::text, 'its own') from public.members where id = '$1'"; }
due() { q "select sum(amount_cents)::bigint from public.customer_statement_items('$ws', '$1', 'infinity')"; }
booked_for() { q "select member_id from public.session_bookings where session_id = '$1'"; }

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
# race NAME HOLDER CONTENDER: the holder's statements run and its transaction stays open; the contender must be seen waiting
# on a lock. What each one was told is in $scratch/NAME.a and NAME.b afterwards.
race() {
  local name=$1 a b
  rm -f "$scratch/ready"
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$name.a" 2>&1 <<SQL &
begin;
set local statement_timeout = '30s';
$2
reset role;
\! touch '$scratch/ready'
select pg_sleep(3);
commit;
SQL
  a=$!
  wait_marker "$scratch/ready" || { cat "$scratch/$name.a" >&2; exit 1; }
  PGAPPNAME="join-race-$name" psql "$url" -X -qAt >"$scratch/$name.b" 2>&1 <<SQL &
\set VERBOSITY verbose
begin;
set local statement_timeout = '30s';
$3
commit;
SQL
  b=$!
  wait_lock "join-race-$name" || { cat "$scratch/$name.b" >&2; exit 1; }
  wait "$a" || { echo "::error::the holder of $name failed" >&2; cat "$scratch/$name.a" >&2; exit 1; }
  wait "$b" || true
  expect "$name: no deadlock and nothing hangs" "$(cat "$scratch/$name.a" "$scratch/$name.b" | grep -cE '40P01|57014' || true)" "0"
}
# told NAME: the code the contender was refused with and its reasons, 'done' without one.
told() {
  local code; code=$(sed -n 's/^ERROR: *\([A-Z0-9]\{5\}\):.*/\1/p' "$scratch/$1.b" | head -1)
  if [[ -z "$code" ]]; then echo "done"; else echo "$code$(sed -n 's/^DETAIL: *\(.\)/ \1/p' "$scratch/$1.b" | head -1)"; fi
}
joined='DKU22 {"reasons": ["joined"]}'

# (A) one record into two others, and one request twice
one=$(customer 5000); other=$(customer 3000); goes=$(customer 7000)
race into-two "$(joining "$one" "$goes" "$(revision "$one" "$goes")")" "$(joining "$other" "$goes" "$(revision "$other" "$goes")")"
expect "the second joining is told" "$(told into-two)" "$joined"
expect "the record went into the first" "$(into "$goes")" "$one"
expect "each statement adds up" "$(due "$one")/$(due "$other")" "12000/3000"
one=$(customer 5000); goes=$(customer 7000)
call=$(joining "$one" "$goes" "$(revision "$one" "$goes")" "$(uid)")
race twice "$call" "$call"
expect "the same request gets the first answer" "$(told twice)/$(grep -c '"replayed": true' "$scratch/twice.b" || true)" "done/1"
expect "and joined once" "$(q "select count(*) from public.record_joinings where goes_id = '$goes'")/$(due "$one")" "1/12000"
echo "joining: the second one waited; it was told, or got the first answer"

# (B) each into the other
one=$(customer 5000); other=$(customer 7000)
race crosswise "$(joining "$one" "$other" "$(revision "$one" "$other")")" "$(joining "$other" "$one" "$(revision "$other" "$one")")"
expect "the way back is refused" "$(told crosswise)" "$joined"
expect "one went into the other" "$(into "$one")/$(into "$other")" "its own/$one"
expect "the statement adds up" "$(due "$one")" "12000"
echo "crosswise: one way was done, the other one was told"

# (C) an invoice for the record that goes
one=$(customer 5000); goes=$(customer 7000)
race invoice-late "$(joining "$one" "$goes" "$(revision "$one" "$goes")")" "$(invoice "$goes" 900)"
expect "an invoice that comes while it is joined is refused" "$(told invoice-late)" "$joined"
expect "and is not there" "$(due "$one")" "12000"
q "$(invoice "$one" 900)"
expect "the record that stays gets it" "$(due "$one")" "12900"
one=$(customer 5000); goes=$(customer 7000)
race invoice-early "$(invoice "$goes" 900)" "$(joining "$one" "$goes" "$(revision "$one" "$goes")")"
expect "the joining waits for an invoice that came first" "$(told invoice-early)/$(into "$goes")" "done/$one"
expect "and the statement holds it" "$(due "$one")" "12900"
echo "invoice: it was refused, or stands on the statement of the record that stays"

# (D) a class for the record that goes
one=$(customer 5000); goes=$(customer 7000)
race class-late "$(joining "$one" "$goes" "$(revision "$one" "$goes")")" "$(booking "$late" "$goes")"
expect "a class booked while it is joined is refused" "$(told class-late)/$(booked_for "$late")" "$joined/"
answer "select public.book_session_once('$ws', '$(uid)', '$late', '$one')::text;" >/dev/null
expect "the record that stays books it" "$(booked_for "$late")" "$one"
one=$(customer 5000); goes=$(customer 7000)
race class-early "$(booking "$early" "$goes")" "$(joining "$one" "$goes" "$(revision "$one" "$goes")")"
expect "the joining is told that the record changed" "$(told class-early)/$(into "$goes")" "DKU23/its own"
answer "select public.records_join_v1('$ws', '$one', '$goes', '$(revision "$one" "$goes")', '$(uid)')::text;" >/dev/null
expect "asked again it moves the class" "$(into "$goes")/$(booked_for "$early")" "$one/$one"
expect "the statement adds up" "$(due "$one")" "12000"
echo "class: it was refused, or moved with the joining"

# (E) separated while it is joined again, and separated twice
one=$(customer 5000); goes=$(customer 7000)
answer "select public.records_join_v1('$ws', '$one', '$goes', '$(revision "$one" "$goes")', '$(uid)')::text;" >/dev/null
race apart-and-joined "$(separating "$(open_joining "$goes")")" "$(joining "$one" "$goes" "$(revision "$one" "$goes")")"
expect "the joining is told that the record changed" "$(told apart-and-joined)/$(into "$goes")" "DKU23/its own"
expect "each has its own statement again" "$(due "$one")/$(due "$goes")" "5000/7000"
answer "select public.records_join_v1('$ws', '$one', '$goes', '$(revision "$one" "$goes")', '$(uid)')::text;" >/dev/null
expect "asked again they are joined" "$(into "$goes")/$(due "$one")" "$one/12000"
id=$(open_joining "$goes")
race apart-twice "$(separating "$id")" "$(separating "$id")"
expect "the second separating is told" "$(told apart-twice)/$(into "$goes")" 'DKU24 {"used": ["separated"]}/its own'
expect "the statements are their own" "$(due "$one")/$(due "$goes")" "5000/7000"
echo "separating: the second one waited and was told what happened"

# (C) and (D) without the trigger
guards() {
  q "alter table public.invoices $1 trigger member_not_joined_member_id; alter table public.session_bookings $1 trigger member_not_joined_member_id;"
}
guards disable
one=$(customer 5000); goes=$(customer 7000)
race invoice-bare "$(joining "$one" "$goes" "$(revision "$one" "$goes")")" "$(invoice "$goes" 900)"
expect "without the trigger the invoice names the record that went" \
  "$(told invoice-bare)/$(q "select count(*) from public.invoices where member_id = '$goes' and total_cents = 900")" "done/1"
one=$(customer 5000); goes=$(customer 7000)
race class-bare "$(joining "$one" "$goes" "$(revision "$one" "$goes")")" "$(booking "$bare" "$goes")"
expect "and so does the class" "$(told class-bare)/$(booked_for "$bare")" "done/$goes"
guards enable
expect "the triggers are on again" "$(q "select count(*) from pg_trigger where tgname = 'member_not_joined_member_id' and tgenabled = 'D'")" "0"
echo "records join race: one side goes through, the other one waits and is told, and every statement adds up"
