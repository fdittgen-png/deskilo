#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# A link code works once. First two businesses use the same code at the same moment, each for a new customer: the second
# session waits for the first, and is then refused with the words every used code gets, and no customer stays behind in
# its business. Then one business sends the same request twice at the same moment, as an app does after a lost answer: the
# second session waits too, and answers the one customer and the one link the first made, as a replay. A single pgTAP
# transaction cannot show this, so each session is its own psql process on a disposable database.
# Fresh ids per run; a cleanup that fails is a warning. A holder that never took its lock or a contender that never waited
# fails the script: nothing here can pass empty.
set -euo pipefail
url=${1:?usage: business_link_code_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
owner=$(uid)
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  psql "$url" -X -q -v ON_ERROR_STOP=1 >/dev/null 2>&1 <<SQL ||
delete from public.workspaces where created_by = '$owner';
SQL
    echo "::warning::business link code race fixture cleanup failed" >&2
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
as_owner="select set_config('request.jwt.claims', '{\"sub\":\"$owner\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"
# the business that gives its codes away, and the two that use them; the same person owns all three
fixture=$(psql "$url" -X -qAt -v ON_ERROR_STOP=1 <<SQL | tail -1
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('$owner', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$owner@code-race.test', '', now(), now(), now());
begin;
$as_owner
select public.create_workspace('Code giver', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null) as giver \gset
select public.create_workspace('First asker', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null) as first \gset
select public.create_workspace('Second asker', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null) as second \gset
reset role;
commit;
update public.workspaces
   set feature_flags = coalesce(feature_flags, '{}'::jsonb) || '{"invoicing": true, "billingCustomers": true}'
 where id in (:'giver', :'first', :'second');
begin;
$as_owner
select public.make_billing_party_link_code_v1(:'giver', '$(uid)') ->> 'code' as code1 \gset
select public.make_billing_party_link_code_v1(:'giver', '$(uid)') ->> 'code' as code2 \gset
commit;
\echo :giver :first :second :code1 :code2
SQL
)
read -r giver first second code1 code2 <<<"$fixture"
for v in "$giver" "$first" "$second"; do
  [[ "$v" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::fixture incomplete: '$fixture'" >&2; exit 1; }
done
for v in "$code1" "$code2"; do
  [[ "$v" =~ ^[0-9A-Z]{5}-[0-9A-Z]{5}$ ]] || { echo "::error::a link code was not made" >&2; exit 1; }
done
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
# take BUSINESS CODE REQUEST: a new customer from the code; answers record/link/replayed
take() {
  echo "$as_owner select 'took ' || (x ->> 'record_id') || '/' || (x ->> 'link_id') || '/' || (x ->> 'replayed')
          from (select public.link_new_record_by_code_v1('$1', 'customer', '$2', '$3') x) t;"
}
# held BUSINESS: its customers and its links
held() {
  q "select (select count(*) from public.billing_parties where workspace_id = '$1') || '/'
         || (select count(*) from public.billing_party_links where workspace_id = '$1')"
}
# refusal FILE: the code and the words of the error in it
refusal() { sed -n 's/^.*ERROR:  *//p' "$1" | head -1; }
# until_done MESSAGE COMMAND...: waits for the command to succeed, and fails the script when it never does
until_done() {
  local name=$1 i=0
  shift
  while (( i < 100 )); do "$@" && return 0; sleep 0.1; ((i+=1)); done
  echo "::error::$name" >&2
  return 1
}
waits() { [[ $(q "select count(*) from pg_stat_activity where application_name = 'business-link-code-race' and wait_event_type = 'Lock'") != 0 ]]; }

# race FIRST SECOND: the first holds its transaction open until the second waits on a lock; what each said is in
# $scratch/holder and $scratch/contender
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
  PGAPPNAME=business-link-code-race psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose >"$scratch/contender" 2>&1 <<SQL &
begin;
$2
commit;
SQL
  contender=$!
  until_done 'the contender did not wait on a lock' waits
  wait "$holder" || { echo "::error::the first session failed" >&2; cat "$scratch/holder" >&2; exit 1; }
  wait "$contender" || true
  grep -q '^took ' "$scratch/holder" || { echo "::error::the first session got no link" >&2; cat "$scratch/holder" >&2; exit 1; }
}

# two businesses, one code
race "$(take "$first" "$code1" "$(uid)")" "$(take "$second" "$code1" "$(uid)")"
expect "the first business has one customer and its link" "$(held "$first")" "1/1"
expect "nothing stays behind in the second business" "$(held "$second")" "0/0"
psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose >"$scratch/later" 2>&1 <<SQL || true
begin;
$(take "$second" "$code1" "$(uid)")
commit;
SQL
[[ "$(refusal "$scratch/later")" == DKU06:* ]] || { echo "::error::a used code was not refused with DKU06" >&2; cat "$scratch/later" >&2; exit 1; }
expect "the second business is refused as every used code is" "$(refusal "$scratch/contender")" "$(refusal "$scratch/later")"

# one business, one request sent twice
request=$(uid)
race "$(take "$second" "$code2" "$request")" "$(take "$second" "$code2" "$request")"
expect "the request made one customer and one link" "$(held "$second")" "1/1"
made=$(grep '^took ' "$scratch/holder")
expect "the first session made them" "${made##*/}" "false"
expect "the second session answers the same ones, as a replay" "$(grep '^took ' "$scratch/contender" || cat "$scratch/contender")" "${made%/*}/true"
echo "business link code race: one code used by two sessions at once makes one customer and one link"
