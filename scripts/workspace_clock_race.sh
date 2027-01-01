#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# Two connections, and one of them changes the date of a test business: of two that choose at once the second sees that the date
# has changed; a business is never real and dated, whichever of the two begins; a day that is being run and a date that is chosen
# meanwhile wait for each other; two that run a day at once run two days, none twice; the run of every minute waits for no
# second business while it holds the clock of a first one.
#
# Usage: scripts/workspace_clock_race.sh DATABASE_URL (a copy of the replayed database, which may be written to)
set -euo pipefail
DB_URL=${1:?usage: workspace_clock_race.sh database-url}
export PGOPTIONS="${PGOPTIONS:-} -c statement_timeout=60000"
WS=00000000-0000-4000-8000-0000000061a1
OTHER=00000000-0000-4000-8000-0000000061a2
THIRD=00000000-0000-4000-8000-0000000061a4
OWNER=00000000-0000-4000-8000-0000000061a3
DIR=$(mktemp -d)
first='' second=''

# sql TEXT: what the text answers.
sql() { psql "$DB_URL" -X -qAt -v ON_ERROR_STOP=1 <<< "$1"; }
fail() {
  echo "::error::workspace clock: $*" >&2
  for log in "$DIR"/*.log; do [ ! -f "$log" ] || { echo "-- ${log##*/}"; cat "$log"; } >&2; done
  exit 1
}
# The mark of a chosen date and its record refuse a delete, so for this one transaction no trigger runs: only on a copy.
cleanup() {
  sql "begin;
set local session_replication_role = replica;
do \$\$
declare t record;
begin
  for t in select c.relname as name from pg_class c join pg_attribute a on a.attrelid = c.oid and a.attname = 'workspace_id' and not a.attisdropped
            where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' loop
    execute format('delete from public.%I where workspace_id in (%L, %L, %L)', t.name, '$WS', '$OTHER', '$THIRD');
  end loop;
end \$\$;
delete from public.workspaces where id in ('$WS', '$OTHER', '$THIRD');
delete from public.profiles where id = '$OWNER';
delete from auth.users where id = '$OWNER';
commit;"
}
finish() {
  local rc=$?
  trap - EXIT
  touch "$DIR/go"
  for p in $first $second; do kill "$p" 2> /dev/null || true; wait "$p" 2> /dev/null || true; done
  cleanup > /dev/null || { echo '::error::workspace clock: the fixture could not be taken away' >&2; rc=1; }
  rm -rf "$DIR"
  exit "$rc"
}
trap finish EXIT

cleanup > /dev/null
sql "insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('$OWNER', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'clock-owner@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, environment, country_code, currency_code, timezone, created_by, feature_flags)
select x.id::uuid, 'Clock race', 'dev', 'FR', 'EUR', 'Europe/Paris', '$OWNER', '{\"systemDate\": true}' from (values ('$WS'), ('$OTHER'), ('$THIRD')) x(id);
insert into public.members (workspace_id, user_id, status, is_owner)
select w.id, '$OWNER', 'active', true from public.workspaces w where w.id in ('$WS', '$OTHER', '$THIRD')
on conflict do nothing;"

as_owner="set role authenticated; select set_config('request.jwt.claims', '{\"sub\":\"$OWNER\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', false) is null;"
# revision BUSINESS: the one somebody has in view now
revision() { sql "select coalesce((select revision from public.workspace_clocks where workspace_id = '$1'), 0);"; }
# choose BUSINESS DAYS REVISION: the owner chooses ten o'clock, so many days from now
choose() { echo "$as_owner select 'answer ' || (public.set_workspace_clock_v1('$1', (now() at time zone 'Europe/Paris')::date + $2 + time '10:00', $3) ->> 'days_left');"; }
run_day="$as_owner select 'answer ' || (public.workspace_day_run_v1('$WS') ->> 'days_left');"
real() { echo "update public.workspaces set environment = 'prod' where id = '$1';"; }

# hold ISOLATION TEXT: the first connection begins, does this and waits for the word go; then it does $3, if given, and ends.
hold() {
  rm -f "$DIR/ready" "$DIR/go"
  PGAPPNAME=clock_first psql "$DB_URL" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose > "$DIR/first.log" 2>&1 <<SQL &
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
  PGAPPNAME=clock_second psql "$DB_URL" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose > "$DIR/second.log" 2>&1 <<< "$1" &
  second=$!
}
# until_it_waits: the second connection stands at a lock.
until_it_waits() {
  for _ in $(seq 100); do
    [ "$(sql "select count(*) from pg_stat_activity where application_name = 'clock_second' and datname = current_database() and wait_event_type = 'Lock';")" = 0 ] || return 0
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

# Two that choose at once with the same date in view: one date, one line in the record, and the other is told to look again.
hold 'read committed' "$(choose "$WS" -20 0)"
beside "$(choose "$WS" -10 0)"
until_it_waits
touch "$DIR/go"
ends 'one chooses the date' first 0 '^answer 0'
ends 'the other hears that it has changed' second 3 'DKT03'
is 'one change is written down' "select count(*) from public.workspace_clock_changes where workspace_id = '$WS';" 1

# A date is being chosen while somebody makes the business real, and the other way round: never both.
hold 'read committed' "$(choose "$WS" -25 "$(revision "$WS")")"
beside "$(real "$WS")"
until_it_waits
touch "$DIR/go"
ends 'the date is chosen' first 0 '^answer 0'
ends 'a business with a date does not become real' second 3 'DKT02'
hold 'read committed' "$(real "$OTHER")"
beside "$(choose "$OTHER" -15 0)"
until_it_waits
touch "$DIR/go"
ends 'a business becomes real' first 0
ends 'a business that became real gets no date' second 3 'DKT02'
is 'none is real and dated' "select string_agg(w.environment || ' ' || (c.workspace_id is not null), ', ' order by w.environment) from public.workspaces w left join public.workspace_clocks c on c.workspace_id = w.id where w.id in ('$WS', '$OTHER');" 'dev true, prod false'

# A day is being run while a date is chosen: the choice was made looking at the day before, so it is refused.
sql "$(choose "$WS" -21 "$(revision "$WS")")" > /dev/null
ran="select count(*) filter (where counts) || ' ' || count(distinct (day, job)) filter (where counts) || ' ' || count(distinct day) filter (where counts) from public.workspace_clock_days where workspace_id = '$WS';"
seen=$(revision "$WS")
hold 'read committed' "$run_day"
beside "$(choose "$WS" -30 "$seen")"
until_it_waits
touch "$DIR/go"
ends 'the day is run' first 0 '^answer 3'
ends 'a date chosen meanwhile is refused' second 3 'DKT03'
is 'one day with its four jobs' "$ran" '4 4 1'

# Two that run a day at once: the second runs the next one.
hold 'read committed' "$run_day"
beside "$run_day"
until_it_waits
touch "$DIR/go"
ends 'one runs a day' first 0 '^answer 2'
ends 'the other runs the day after it' second 0 '^answer 1'
is 'three days, no job twice' "$ran" '12 12 3'

# A date that goes back is being chosen while somebody runs a day: there is no day left to run.
hold 'read committed' "$(choose "$WS" -30 "$(revision "$WS")")"
beside "$run_day"
until_it_waits
touch "$DIR/go"
ends 'the date goes back' first 0 '^answer 0'
ends 'the run finds nothing to do' second 0 '^answer 0'
is 'no day after it counts as run' "$ran" '0 0 0'

# The run of every minute meets a reader of two businesses, such as the run that sends the notices of the sessions. The reader
# has the clock of one and comes for the other, while the run has the other: it must not wait, or neither goes on.
sql "$(choose "$WS" -40 "$(revision "$WS")")" > /dev/null
sql "$(choose "$THIRD" -40 "$(revision "$THIRD")")" > /dev/null
sql "update public.workspace_clocks set jobs_at = null where workspace_id in ('$WS', '$THIRD');"
served="select count(jobs_at) from public.workspace_clocks where workspace_id in ('$WS', '$THIRD');"
# Whichever business the run begins with: both end, none at a deadlock.
for pair in "$WS $THIRD" "$THIRD $WS"; do
  read -r one two <<< "$pair"
  hold 'read committed' "select public.business_now('$one') is null;" "select 'read ' || (public.business_now('$two') is not null);"
  beside "select 'ran ' || (public.workspace_clock_days_tick() is not null);"
  sleep 2 # longer than a server waits before it looks for a deadlock: the reader would find it, and be the one that is ended
  touch "$DIR/go"
  ends 'a reader of two businesses ends beside the run of every minute' first 0 '^read true'
  ends 'and so does the run' second 0 '^ran true'
done
# The run goes past the business that the reader has: it does not wait for the word.
for pair in "$WS $THIRD" "$THIRD $WS"; do
  read -r one two <<< "$pair"
  hold 'read committed' "select public.business_now('$one') is null;" "select 'read ' || (public.business_now('$two') is not null);"
  beside "begin; select public.workspace_clock_hold_next('$two'); select 'free ' || public.workspace_clock_hold_next('$one'); commit;"
  ends 'the run goes past a business that somebody reads' second 0 '^free false'
  touch "$DIR/go"
  ends 'and the reader gets the clocks of both' first 0 '^read true'
done
sql 'select public.workspace_clock_days_tick();' > /dev/null
is 'the next run has the minutes of both' "$served" 2
echo 'workspace clock: every order of two connections ends as it has to'
