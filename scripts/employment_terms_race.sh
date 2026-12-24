#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Two people change one employment at the same moment. pgTAP 899 runs in one transaction and cannot show it; here each side
# is its own psql process on CI's disposable database.
#   (A) two terms are written from one revision: the second WAITS, then is told that it changed, and one is written;
#   (B) an end and a new term from one revision: the same;
#   (C) a bank account is stated while its person erases their membership: it WAITS, then is refused, and none is kept;
#   (D) an account is stated first and the person erases their membership: the erasure WAITS and takes it along;
#   (E) somebody is engaged as an employee while their employment is ended: it WAITS, then is refused;
#   (F) a right is taken away while its holder waits: the terms are not written.
# A holder that never took its lock, or a contender that never waited, fails the script: nothing here can pass empty.
# Fresh ids per run; the database is disposable, so nothing is cleaned up.
set -euo pipefail
url=${1:?usage: employment_terms_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
ws=$(uid); owner=$(uid); emil=$(uid); erik=$(uid); lena=$(uid); pay=$(uid); role=$(uid)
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
select x, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', x || '@employment-race.test', '', now(), now(), now()
  from unnest(array['$owner', '$emil', '$erik', '$lena', '$pay']::uuid[]) x;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
values ('$ws', 'Employment race', 'FR', 'EUR', 'Europe/Paris', '$owner', '{"employees": true, "customRoles": true, "services": true, "sessions": true}');
insert into public.members (workspace_id, user_id, is_owner, is_admin, status)
values ('$ws', '$owner', true, true, 'active'), ('$ws', '$emil', false, false, 'active'), ('$ws', '$erik', false, false, 'active'),
       ('$ws', '$lena', false, false, 'active'), ('$ws', '$pay', false, false, 'active');
insert into public.workspace_roles (id, workspace_id, key, permissions, names, active, builtin)
values ('$role', '$ws', 'pay', '{managePay}', '{"en": "Pay"}', true, false);
insert into public.workspace_role_members (workspace_id, role_id, member_id)
select '$ws', '$role', id from public.members where workspace_id = '$ws' and user_id = '$pay';
SQL
member() { q "select id from public.members where workspace_id = '$ws' and user_id = '$1'"; }
emil_member=$(member "$emil"); erik_member=$(member "$erik"); lena_member=$(member "$lena")

# save PERSON FOLLOWS FROM: new terms of Emil's; ended FOLLOWS UNTIL: the end of his employment
save() { echo "$(as "$1") select public.employment_term_save_v1('$ws', gen_random_uuid(), '$emil_member', $2, null, '$3')::text;"; }
ended() { echo "$(as "$owner") select public.employment_end_v1('$ws', gen_random_uuid(), '$emil_member', $1, '$2')::text;"; }
# account MEMBER: a first bank account of theirs; erased PERSON: that person erases their membership
account() { echo "$(as "$owner") select public.employee_bank_save_v1('$ws', gen_random_uuid(), '$1', 0, 'Race', 'FR7630006000011234567890189', '')::text;"; }
erased() { echo "$(as "$1") select public.erase_my_membership('$ws')::text;"; }
engaged() { echo "$(as "$owner") select public.session_practitioner_save_v1('$ws', null, 'Emil', '', '{}', '[]', null, '[{\"kind\":\"employee\",\"member_id\":\"$emil_member\",\"valid_from\":\"2030-06-01\"}]')::text;"; }
revisions() { q "select count(*) from public.employment_terms where member_id = '$emil_member'"; }
accounts() { q "select count(*) from public.employee_bank_revisions where member_id = '$1'"; }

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
# race NAME HOLDER CONTENDER WANT: the first keeps its transaction open until the second waits for it, twenty seconds at most.
# WANT is what the second says at its end: a part of its answer, or of its refusal.
race() {
  local name=$1 holder contender
  rm -f "$scratch/ready" "$scratch/go"
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$name.a" 2>&1 <<SQL &
begin;
$2
\! touch '$scratch/ready'
\! i=0; while [ ! -e '$scratch/go' ] && [ \$i -lt 200 ]; do sleep 0.1; i=\$((i+1)); done
commit;
SQL
  holder=$!
  wait_marker "$scratch/ready" || { cat "$scratch/$name.a" >&2; exit 1; }
  PGAPPNAME="employment-race-$name" psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose >"$scratch/$name.b" 2>&1 <<SQL &
begin;
$3
commit;
SQL
  contender=$!
  wait_lock "employment-race-$name" || { cat "$scratch/$name.b" >&2; exit 1; }
  touch "$scratch/go"
  wait "$holder" || { echo "::error::$name: the first failed" >&2; cat "$scratch/$name.a" >&2; exit 1; }
  wait "$contender" || true
  grep -qF -- "$4" "$scratch/$name.b" || { echo "::error::$name: the second did not say $4" >&2; cat "$scratch/$name.b" >&2; exit 1; }
}


race twice "$(save "$owner" 0 2030-01-01)" "$(save "$owner" 0 2030-02-01)" employment_changed
expect "one of the two is written" "$(revisions)" "1"
echo "two terms from one revision: the second waited and was told that it changed"

race ending "$(ended 1 2030-03-01)" "$(save "$owner" 1 2030-04-01)" employment_changed
expect "the end alone is written" "$(revisions)" "2"
echo "an end first: the new terms waited and were refused"

q "begin; $(save "$owner" 2 2030-05-01) commit;" >/dev/null
race engaged "$(ended 3 2030-05-15)" "$(engaged)" employee_without_terms
echo "an end first: the engagement waited and was refused"

race righted "select 1 from public.members where id = '$emil_member' for update; delete from public.workspace_role_members where role_id = '$role';" "$(save "$pay" 4 2030-07-01)" DKN01
expect "nothing is written without the right" "$(revisions)" "4"
echo "a right taken away first: its holder waited and was refused"

race kept "$(account "$erik_member")" "$(erased "$erik")" ""
expect "the account went with the membership" "$(accounts "$erik_member")" "0"
echo "an account first: the erasure waited and took it along"

race late "$(erased "$lena")" "$(account "$lena_member")" account_erased
expect "no account is kept" "$(accounts "$lena_member")" "0"
echo "the erasure first: the account waited and was refused"
