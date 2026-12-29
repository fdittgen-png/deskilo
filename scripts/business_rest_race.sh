#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# Two connections, and one of them puts a business to rest: a write that began before is there when the rest begins, a write that
# comes while it begins is refused, two that ask at once put it to rest once, a server that is busy says so after two seconds and
# changes nothing, and a transaction whose view is older than the rest or the waking writes nothing.
#
# Usage: scripts/business_rest_race.sh DATABASE_URL (a copy of the replayed database, which may be written to)
set -euo pipefail
DB_URL=${1:?usage: business_rest_race.sh database-url}
export PGOPTIONS="${PGOPTIONS:-} -c statement_timeout=20000"
WS=00000000-0000-4000-8000-0000000057a1
OWNER=00000000-0000-4000-8000-0000000057a2
OPERATOR=00000000-0000-4000-8000-0000000057a3
DIR=$(mktemp -d)
first='' second=''

# sql TEXT: what the text answers.
sql() { psql "$DB_URL" -X -qAt -v ON_ERROR_STOP=1 <<< "$1"; }
fail() {
  echo "::error::business rest: $*" >&2
  for log in "$DIR"/*.log; do [ ! -f "$log" ] || { echo "-- ${log##*/}"; cat "$log"; } >&2; done
  exit 1
}
# Its records refuse a delete, so for this one transaction no trigger runs: only on a copy.
cleanup() {
  sql "begin;
set local session_replication_role = replica;
do \$\$
declare t record;
begin
  for t in select c.relname as name from pg_class c join pg_attribute a on a.attrelid = c.oid and a.attname = 'workspace_id' and not a.attisdropped
            where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' loop
    execute format('delete from public.%I where workspace_id = %L', t.name, '$WS');
  end loop;
end \$\$;
delete from storage.objects where name like '$WS/%';
delete from public.workspaces where id = '$WS';
delete from public.platform_admins where user_id = '$OPERATOR';
delete from public.profiles where id in ('$OWNER', '$OPERATOR');
delete from auth.users where id in ('$OWNER', '$OPERATOR');
commit;"
}
finish() {
  local rc=$?
  trap - EXIT
  touch "$DIR/go"
  for p in $first $second; do kill "$p" 2> /dev/null || true; wait "$p" 2> /dev/null || true; done
  cleanup > /dev/null || { echo '::error::business rest: the fixture could not be taken away' >&2; rc=1; }
  rm -rf "$DIR"
  exit "$rc"
}
trap finish EXIT

cleanup > /dev/null
sql "insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select x.id::uuid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', x.mail, '', now(), now(), now()
  from (values ('$OWNER', 'rest-owner@deskilo.test'), ('$OPERATOR', 'rest-operator@deskilo.test')) x(id, mail);
insert into public.platform_admins (user_id) values ('$OPERATOR');
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values ('$WS', 'Rest race', 'FR', 'EUR', 'Europe/Paris', '$OWNER');"

as_operator="set role authenticated; select set_config('request.jwt.claims', '{\"sub\":\"$OPERATOR\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', false) is null;"
rest="$as_operator select 'answer ' || (public.operator_rest_business_v1('$WS', 'moving_away') ->> 'since');"
wake="$as_operator select 'answer ' || (public.operator_wake_business_v1('$WS') ->> 'at_rest');"
write() { echo "insert into public.levels (workspace_id, name) values ('$WS', '$1');"; }

# hold ISOLATION TEXT: the first connection begins, does this and waits for the word go; then it does $3, if given, and ends.
hold() {
  rm -f "$DIR/ready" "$DIR/go"
  PGAPPNAME=rest_first psql "$DB_URL" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose > "$DIR/first.log" 2>&1 <<SQL &
begin isolation level $1;
$2
\\! touch '$DIR/ready'
\\! while [ ! -f '$DIR/go' ]; do sleep 0.05; done
${3:-}
commit;
SQL
  first=$!
  until [ -f "$DIR/ready" ]; do
    kill -0 "$first" 2> /dev/null || fail 'the first connection ended before it was ready'
    sleep 0.05
  done
}
# beside TEXT: a second connection does this meanwhile.
beside() {
  PGAPPNAME=rest_second psql "$DB_URL" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose > "$DIR/second.log" 2>&1 <<< "$1" &
  second=$!
}
# until_it_waits: the second connection stands at a lock.
until_it_waits() {
  for _ in $(seq 100); do
    [ "$(sql "select count(*) from pg_stat_activity where application_name = 'rest_second' and datname = current_database() and wait_event_type = 'Lock';")" = 0 ] || return 0
    kill -0 "$second" 2> /dev/null || fail 'the second connection did not wait'
    sleep 0.05
  done
  fail 'the second connection never waited'
}
# ends LABEL WHICH EXIT [WORDS]: the first or second connection ended so and said these words.
ends() {
  local code=0
  if [ "$2" = first ]; then wait "$first" || code=$?; first=''; else wait "$second" || code=$?; second=''; fi
  [ "$code" = "$3" ] || fail "$1: exit $code instead of $3"
  [ -z "${4:-}" ] || grep -q "$4" "$DIR/$2.log" || fail "$1: without the words '$4'"
  echo "$1: as expected"
}
# is LABEL QUERY WANTED
is() { local v; v=$(sql "$2"); [ "$v" = "$3" ] || fail "$1: '$v' instead of '$3'"; echo "$1: as expected"; }
resting="select count(*) from public.businesses_at_rest where workspace_id = '$WS';"

# A write that began before: the rest waits for it, and it is there when the rest begins.
hold 'read committed' "$(write before)"
beside "$rest"
until_it_waits
touch "$DIR/go"
ends 'a write that began before ends well' first 0
ends 'the rest waited for it' second 0 '^answer 2'
is 'the write is there, and the business rests' "select (select count(*) from public.levels where workspace_id = '$WS' and name = 'before') || ' ' || (${resting%;});" '1 1'
sql "$wake" > /dev/null

# A write that comes while the rest begins, in a transaction that wrote nothing yet.
hold 'read committed' "$rest reset role;"
beside "$(write meanwhile)"
until_it_waits
touch "$DIR/go"
ends 'the rest begins' first 0 '^answer 2'
ends 'a write that comes meanwhile is refused' second 3 'DKR24'

# Two that wake at once, then two that put to rest at once: one change, one note of it.
sql "$wake" > /dev/null
audit="select count(*) from public.database_authority_audit where action = 'business_rested' and detail -> 'businesses' ? '$WS';"
before=$(sql "$audit")
hold 'read committed' "$rest"
beside "$rest"
until_it_waits
touch "$DIR/go"
ends 'one puts it to rest' first 0 '^answer 2'
ends 'the other gets the same answer' second 0 '^answer 2'
[ "$(grep '^answer' "$DIR/first.log")" = "$(grep '^answer' "$DIR/second.log")" ] || fail 'the two answers name two moments'
is 'it rests once' "$resting" 1
is 'and is noted once' "$audit" "$((before + 1))"
hold 'read committed' "$wake"
beside "$wake"
until_it_waits
touch "$DIR/go"
ends 'one wakes it' first 0 '^answer false'
ends 'the other hears that it is awake' second 3 'DKR26'
is 'it is awake' "$resting" 0

# A busy server: a transaction that wrote and does not end. The answer comes after two seconds, and nothing is changed.
hold 'read committed' "$(write long)"
beside "$rest"
ends 'a busy server says try again' second 3 'DKR25'
is 'and nothing was changed' "$resting" 0
touch "$DIR/go"
ends 'the long write ends well' first 0
is 'and it is there' "select count(*) from public.levels where workspace_id = '$WS' and name = 'long';" 1

# A view that is older than the rest, or than the waking: it cannot see the change, so it writes nothing.
for level in 'repeatable read' serializable; do
  hold "$level" "select count(*) from public.workspaces;" "$(write older)"
  sql "$rest" > /dev/null
  touch "$DIR/go"
  ends "$level, older than the rest: refused" first 3 'DKR25'
  hold "$level" "select count(*) from public.workspaces;" "$(write older)"
  sql "$wake" > /dev/null
  touch "$DIR/go"
  ends "$level, older than the waking: refused" first 3 'DKR25'
  hold "$level" "select count(*) from public.workspaces;" "$(write "$level")"
  touch "$DIR/go"
  ends "$level, with a view of today: written" first 0
done
is 'nothing of an older view was written' "select count(*) from public.levels where workspace_id = '$WS' and name = 'older';" 0
# The files follow the same rule as the rows: a file that began before is there when the rest begins, one that comes meanwhile is refused,
# and a view older than the rest writes none.
sql "insert into public.members (workspace_id, user_id, status, is_owner)
select '$WS', '$OWNER', 'active', true
 where not exists (select 1 from public.members m where m.workspace_id = '$WS' and m.user_id = '$OWNER');"
as_owner="set role authenticated; select set_config('request.jwt.claims', '{\"sub\":\"$OWNER\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', false) is null;"
put() { echo "insert into storage.objects (bucket_id, name) values ('floor-plans', '$WS/$1');"; }
hold 'read committed' "$as_owner $(put before)"
beside "$rest"
until_it_waits
touch "$DIR/go"
ends 'a file that began before ends well' first 0
ends 'the rest waited for the file' second 0 '^answer 2'
sql "$wake" > /dev/null
hold 'read committed' "$rest reset role;"
beside "$as_owner $(put meanwhile)"
until_it_waits
touch "$DIR/go"
ends 'the rest begins before the file' first 0 '^answer 2'
ends 'a file that comes meanwhile is refused' second 3 'DKR24'
sql "$wake" > /dev/null
hold 'repeatable read' "$as_owner select count(*) from public.workspaces;" "$(put older)"
sql "$rest" > /dev/null
touch "$DIR/go"
ends 'a file with an older view is refused' first 3 'DKR25'
sql "$wake" > /dev/null
is 'one file was written' "select string_agg(name, ',') from storage.objects where name like '$WS/%';" "$WS/before"
echo 'business rest: every order of two connections ends as it has to'
