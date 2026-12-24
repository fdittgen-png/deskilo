#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# A client record is disposed of once, and nothing is written to it or held of it behind the disposal's back. pgTAP 899 runs
# in one transaction and cannot show it; here each side is its own psql process on CI's disposable database.
#   (A) two runs over the same three records, one per action: the second WAITS, then names them gone, gone and changed; each
#       record has one act;
#   (B) a note is written while its record is archived: it WAITS, then is refused, and the record has no note of it;
#   (C) a hold is placed on a record while a run takes it: the run WAITS, then leaves it out as held;
#   (D) a hold is placed on the whole business while a run takes a record: the same;
#   (E) a hold is placed on a record that a run is erasing: it WAITS, then is refused;
#   (F) a record is created while its client erases their membership: it WAITS, then is refused, and nothing is written;
#   (G) a run takes a record while its client erases their membership: it WAITS, then names the record gone, with one act;
#   (H) a note is written on a held record while its client erases their membership: it WAITS, then is refused.
# A holder that never took its lock, or a contender that never waited, fails the script: nothing here can pass empty.
# Fresh ids per run; the database is disposable, so nothing is cleaned up.
set -euo pipefail
url=${1:?usage: client_record_disposal_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
ws=$(uid); owner=$(uid); client=$(uid); other=$(uid); third=$(uid); anonymise=$(uid); erase=$(uid); archive=$(uid)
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
select x, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', x || '@disposal-race.test', '', now(), now(), now()
  from unnest(array['$owner', '$client', '$other', '$third']::uuid[]) x;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
values ('$ws', 'Disposal race', 'FR', 'EUR', 'Europe/Paris', '$owner', '{"clientRecords": true}');
insert into public.members (workspace_id, user_id, is_owner, is_admin, status)
values ('$ws', '$owner', true, true, 'active'), ('$ws', '$client', false, false, 'active'),
       ('$ws', '$other', false, false, 'active'), ('$ws', '$third', false, false, 'active');
insert into public.retention_policies (id, workspace_id, name, period_months, basis, clock_start, end_action)
values ('$anonymise', '$ws', 'Anonymise', 1, 'Our rule', 'record_date', 'anonymise'),
       ('$erase', '$ws', 'Erase', 1, 'Our rule', 'record_date', 'erase'),
       ('$archive', '$ws', 'Archive', 1, 'Our rule', 'record_date', 'archive');
SQL

# record POLICY: a record of the client $client that is due by that policy; prints its id
record() {
  q "insert into public.client_records (workspace_id, member_id, purpose, category, retention_policy_id, retention_policy_version,
       author_member_id, created_at)
     select '$ws', c.id, 'Follow-up', 'operational', '$1', 1, o.id, now() - interval '3 months'
       from public.members c, public.members o
      where c.workspace_id = '$ws' and c.user_id = '$client' and o.workspace_id = '$ws' and o.user_id = '$owner' returning id"
}
# run RECORD...: a run over those records, as the preview showed them, in a request of its own
run() {
  local list="" r
  for r in "$@"; do list+="${list:+,}{\"record_id\":\"$r\",\"revision\":1,\"note_revisions\":0,\"policy_version\":1}"; done
  echo "$(as "$owner") select public.client_record_disposal_run_v1('$ws', gen_random_uuid(), '[$list]')::text;"
}
note() { echo "$(as "$owner") select public.client_record_note_write_v1('$ws', gen_random_uuid(), '$1', gen_random_uuid(), 0, 'operational', 'Late')::text;"; }
# hold RECORD|null: a hold on that record, or on the whole business
hold() { echo "$(as "$owner") select public.client_record_hold_place_v1('$ws', gen_random_uuid(), $1, 'A claim')::text;"; }
# created: a new record of the client; erased: the client erases their membership
created() {
  local member; member=$(q "select id from public.members where workspace_id = '$ws' and user_id = '$client'")
  echo "$(as "$owner") select public.client_record_create_v1('$ws', gen_random_uuid(), '$member', 'Late record', 'operational')::text;"
}
erased() { echo "$(as "$client") select public.erase_my_membership('$ws')::text;"; }
# acts RECORD: how many acts are kept of it
acts() { q "select count(*) from public.client_record_disposals where record_id = '$1'"; }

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
  PGAPPNAME="disposal-race-$name" psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose >"$scratch/$name.b" 2>&1 <<SQL &
begin;
$3
commit;
SQL
  contender=$!
  wait_lock "disposal-race-$name" || { cat "$scratch/$name.b" >&2; exit 1; }
  touch "$scratch/go"
  wait "$holder" || { echo "::error::$name: the first failed" >&2; cat "$scratch/$name.a" >&2; exit 1; }
  wait "$contender" || true
  grep -qF -- "$4" "$scratch/$name.b" || { echo "::error::$name: the second did not say $4" >&2; cat "$scratch/$name.b" >&2; exit 1; }
}

one=$(record "$anonymise"); two=$(record "$erase"); three=$(record "$archive")
race twice "$(run "$one" "$two" "$three")" "$(run "$three" "$two" "$one")" '"done": []'
for r in "$one" "$two"; do
  grep -qF "{\"reason\": \"gone\", \"record_id\": \"$r\"}" "$scratch/twice.b" || { echo "::error::the second run did not name $r gone" >&2; cat "$scratch/twice.b" >&2; exit 1; }
done
grep -qF "{\"reason\": \"changed\", \"record_id\": \"$three\"}" "$scratch/twice.b" || { echo "::error::the second run did not name the archived one changed" >&2; exit 1; }
expect "each record has one act" "$(acts "$one"),$(acts "$two"),$(acts "$three")" "1,1,1"
echo "two runs: the second waited, and named the three gone, gone and changed"

four=$(record "$archive")
race note "$(run "$four")" "$(note "$four")" record_archived
expect "no note was written behind the disposal" "$(q "select count(*) from public.client_record_note_revisions where record_id = '$four'")" "0"
echo "a disposal first: the note waited and was refused"

five=$(record "$erase")
race held "$(hold "'$five'")" "$(run "$five")" '"reason": "held"'
expect "the held record is there, without an act" "$(q "select count(*) from public.client_records where id = '$five'"),$(acts "$five")" "1,0"
echo "a hold on the record first: the run waited and left it out"

six=$(record "$erase")
race erased "$(run "$six")" "$(hold "'$six'")" hold_record
echo "an erasure first: the hold waited and was refused"

race created "$(erased)" "$(created)" DKN01
expect "no record was written behind the erasure" "$(q "select count(*) from public.client_records where workspace_id = '$ws' and purpose = 'Late record'")" "0"
echo "the erasure of a membership first: the new record waited and was refused"

client=$other
eight=$(record "$erase")
race membership "$(erased)" "$(run "$eight")" '"reason": "gone"'
expect "the record of the erased membership has one act" "$(acts "$eight")" "1"
echo "the erasure of a membership first: the run waited and named the record gone"

client=$third
nine=$(record "$erase")
q "begin; $(hold "'$nine'") commit;" >/dev/null
race marked "$(erased)" "$(note "$nine")" record_archived
expect "the held record is there, without the note" "$(q "select (select count(*) from public.client_records where id = '$nine') || ',' || (select count(*) from public.client_record_note_revisions where record_id = '$nine')")" "1,0"
echo "the erasure of a membership first: the note on the held record waited and was refused"

seven=$(record "$anonymise")
race whole "$(hold null)" "$(run "$seven")" '"reason": "held"'
expect "the record is as it was, without an act" "$(q "select state from public.client_records where id = '$seven'"),$(acts "$seven")" "active,0"
echo "a hold on the whole business first: the run waited and left the record out"
