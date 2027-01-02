#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# #5180 row 5 -- an upgrade that breaks, or a server that is lost in the middle of one, ends in a working installation.
#
# scripts/upgrade_equivalence_check.sh shows that an upgrade that runs through equals a fresh install, the lifecycle check
# that an install of an EMPTY project resumes where it stopped, scripts/restore_check.sh that a backup comes back into an
# installation of the same version. This joins them on an installation with rows in it:
#
#   the server     the migrations up to BASELINE, two businesses (supabase/restore/seed.sql) and some years of bookings.
#   a backup       scripts/backup.py out, as docs/guides/OPERATIONS.md says. Then people work on: a booking and a payment.
#   the upgrade    every migration up to BREAK_AT and the NEWEST ones are broken once in their last statement, and at BREAK_AT
#                  the connection is cut as well. After each break every row and every definition of the database has to be
#                  what it was before. At BREAK_AT the upgrade stops, the version is the one before, the books agree, and somebody books a seat.
#
# From there three ways lead on, and each has to end in the newest version with the same definitions as an upgrade that was
# never broken, with books that agree and every record in its own business:
#
#   go on          start the same migration again, then the next ones. Nothing is lost.
#   lost, old      the server is gone: a new installation of the version of the backup, in, and the upgrade. Exactly what came
#                  after the backup is missing.
#   lost, late     the server stopped and can still be read: a backup of it now, a new installation of the version it stopped
#                  at, in, and the rest of the upgrade. Nothing is lost.
#
# What does not fit is refused: a backup of the stopped server goes neither into the version of before nor into the newest.
# And the check has to be able to fail: a file that keeps its first half when it breaks is found.
#
# The last lines say how long each step took, for the target of the guide: at most one day of data, back within one working
# day. They are times of this machine, without the network between an operator and a server: see docs/testing/BROKEN_UPGRADE.md.
#
#   scripts/broken_upgrade_check.sh [<db url>]
#
# The address is accepted so that the database preview can run this by name; the work goes through docker exec, in databases
# of its own, which are dropped at the end. BOOKINGS sets how many bookings the server has.
set -uo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
TEMPLATE="${TEMPLATE:-deskilo_lifecycle_empty}"
# The first version whose migrations know a business at rest. The seed of the restore drill fits it; when the seed needs a
# newer one some day, this number goes up with it.
BASELINE="${BASELINE:-1560}"
# A migration that rewrites rows, so that half of it would be seen.
BREAK_AT="${BREAK_AT:-1572}"
# So many of the newest migrations are broken too. Those between were the newest on an earlier night.
NEWEST="${NEWEST:-12}"
BOOKINGS="${BOOKINGS:-100000}"
P=deskilo_broken
SERVER=${P}_server STRAIGHT=${P}_straight FIRST=${P}_first OLD=${P}_old LATE=${P}_late
OUT="${BROKEN_OUT:-}"
[ -n "$OUT" ] || { if [ -d preview ]; then OUT=preview/broken-upgrade; else OUT=report/broken-upgrade; fi; }
WORK="$(mktemp -d -t deskilo-broken-XXXXXX)"

fail() { echo "::error::broken upgrade: $*"; exit 1; }
say() { printf '  %s\n' "$*"; }

C="$(docker ps --format '{{.Names}}' | grep -E '^supabase_db' | head -1)"
[ -n "$C" ] || fail "the local stack's database container is not running"
# The superuser of the disposable stack, and the role an installer uses.
asql() { docker exec -i -e PGPASSWORD=postgres "$C" psql -X -h 127.0.0.1 -U supabase_admin "$@"; }
psq() { local db=$1; shift; docker exec -i -e PGPASSWORD=postgres "$C" psql -X -h 127.0.0.1 -U postgres -d "$db" "$@"; }

made_template=0
drop_ours() {
  local db
  for db in "$SERVER" "$STRAIGHT" "$FIRST" "$OLD" "$LATE"; do
    asql -d postgres -q -c "drop database if exists $db with (force)" >/dev/null 2>&1
  done
}
cleanup() {
  drop_ours
  [ "$made_template" = 0 ] || asql -d postgres -q -c "drop database if exists $TEMPLATE with (force)" >/dev/null 2>&1
  rm -rf "$WORK"
}
trap cleanup EXIT
mkdir -p "$OUT"
began=$SECONDS

echo "--- the empty project"
if [ "$(asql -d postgres -At -c "select count(*) from pg_database where datname = '$TEMPLATE'")" != 1 ]; then
  made_template=1
  KEEP_EMPTY=1 PREPARE_ONLY=1 bash "$HERE/instance_lifecycle_check.sh" > "$OUT/empty-project.log" 2>&1 \
    || { tail -20 "$OUT/empty-project.log"; fail "could not prepare the empty project"; }
fi
OWNER="$(asql -d postgres -At -c "select pg_get_userbyid(datdba) from pg_database where datname = 'postgres'")"
drop_ours
# copy_of SOURCE NEW: Postgres copies only a database nobody is connected to, and a session that has just ended may still be there.
copy_of() {
  asql -d postgres -q -At -c "select count(pg_terminate_backend(pid)) from pg_stat_activity where datname = '$1'" >/dev/null
  asql -d postgres -q -v ON_ERROR_STOP=1 -c "create database $2 template $1 owner $OWNER" || fail "could not copy $1 to $2"
}

# ---------------------------------------------------------------- the migrations
version_of() { local n="${1##*/}"; n="${n%%_*}"; echo "$((10#$n))"; }
latest=0
for f in supabase/migrations/*.sql; do v="$(version_of "$f")"; [ "$v" -gt "$latest" ] && latest=$v; done
# The files above $1 and up to $2, in order.
files() { local f v; for f in supabase/migrations/*.sql; do v="$(version_of "$f")"; [ "$v" -gt "$1" ] && [ "$v" -le "$2" ] && echo "$f"; done; true; }
# One file, one transaction, its record with it: what the installer sends (InstanceBuilder.recordedMigrationSql). $2 is
# put behind the file, still inside.
emit() {
  local name; name="$(basename "$1" .sql)"
  printf '\\connect\nbegin;\ncreate schema if not exists supabase_migrations;\n'
  printf 'create table if not exists supabase_migrations.schema_migrations (version text primary key, statements text[], name text, created_by text, idempotency_key text unique, rollback text[]);\n'
  cat "$1"
  printf "\n;\ninsert into supabase_migrations.schema_migrations (version, name) values ('%s', '%s');\n%s\ncommit;\n" "${name%%_*}" "$name" "${2:-}"
}
run_files() { # DATABASE ABOVE UPTO LABEL
  local f
  for f in $(files "$2" "$3"); do emit "$f"; done | psq "$1" -q -v ON_ERROR_STOP=1 > "$OUT/$4.log" 2>&1 \
    || { tail -15 "$OUT/$4.log"; fail "$4: a migration did not apply"; }
  [ "$(marker "$1")" = "$3" ] || fail "$4: the version reads '$(marker "$1")', not $3"
}
marker() { psq "$1" -At -c "select version from public.deskilo_schema_version" 2>/dev/null; }

# ---------------------------------------------------------------- what a database is
# Every definition, one line each (scripts/upgrade_equivalence.sql).
definitions() {
  asql -d "$1" -At -q -v ON_ERROR_STOP=1 < "$HERE/upgrade_equivalence.sql" > "$2.raw" 2> "$2.err" || { cat "$2.err"; fail "could not read $1"; }
  LC_ALL=C grep -vE '^data ' "$2.raw" | LC_ALL=C sort > "$2"; rm -f "$2.raw" "$2.err"
  [ "$(grep -c '' "$2")" -gt 1000 ] || fail "$1 printed only $(grep -c '' "$2") definitions"
}
# The number of rows of every table and a digest of them, one line each.
rows() {
  asql -d "$1" -At -q -v ON_ERROR_STOP=1 > "$2" <<'SQL' || fail "could not read the rows of $1"
select format('select %L || '' '' || count(*) || '' '' || coalesce(md5(string_agg(h, '''' order by h)), ''-'') from (select md5(r::text) as h from %I.%I r) x',
              n.nspname || '.' || c.relname, n.nspname, c.relname)
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
 where c.relkind = 'r' and (n.nspname in ('public', 'supabase_migrations') or (n.nspname, c.relname) in (('auth', 'users'), ('auth', 'identities'), ('storage', 'buckets'), ('storage', 'objects')))
 order by 1 \gexec
SQL
  [ "$(grep -c '' "$2")" -gt 300 ] || fail "$1 printed only $(grep -c '' "$2") tables"
}
whole() { definitions "$1" "$WORK/$2.defs"; rows "$1" "$WORK/$2.rows"; cat "$WORK/$2.defs" "$WORK/$2.rows" > "$WORK/$2"; }
# same A B WORDS: both prints are the same text, or the difference is the report.
same() { diff "$WORK/$1" "$WORK/$2" > "$OUT/$2.diff" || { cut -c1-300 "$OUT/$2.diff" | head -30; fail "$3"; }; }

# Every record that a backup carries, one per line: its table, its id, and a digest of what stands in it without the system
# columns. A table without a business is mostly a list the migrations write themselves, each time under new ids and at another
# moment: there the rest counts, as in scripts/upgrade_equivalence.sql. Nor does the number of a counter in them: what a broken
# migration took of a counter does not come back, so the next one is higher. What belongs to the installation (scripts/recovery/authority.py) is another one in each by right.
records() {
  { printf "create temp table stays (name text);\n"
    PYTHONPATH="$HERE/recovery" python3 -B -c "from authority import EXCLUDED
for name in EXCLUDED: print(f\"insert into stays values ('{name.replace('_', chr(92) + '_').replace('*', '%')}');\")" || echo 'select 1 / 0;'
    cat <<'SQL'
select format('select %L || '' '' || %s || '' '' || md5((to_jsonb(r) - %L::text[])::text) from public.%I r',
              c.relname, case when o.owned then 'r.id' else '''-''' end,
              public.system_column_names() || array(
                select a.attname::text from pg_attribute a where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped and not o.owned
                   and (a.attidentity <> '' or a.atttypid in ('uuid'::regtype, 'timestamptz'::regtype, 'timestamp'::regtype))), c.relname)
  from pg_class c
 cross join lateral (select count(*) = 2 as owned from pg_attribute a
                      where a.attrelid = c.oid and a.attname in ('id', 'workspace_id') and not a.attisdropped) o
 where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and not exists (select 1 from stays s where c.relname like s.name)
 order by c.relname \gexec
SQL
  } | asql -d "$1" -At -q -v ON_ERROR_STOP=1 > "$2.raw" || fail "could not read the records of $1"
  LC_ALL=C sort "$2.raw" > "$2"; rm -f "$2.raw"
  [ "$(grep -c '' "$2")" -gt "$BOOKINGS" ] || fail "$1 printed only $(grep -c '' "$2") records"
}

# What disagrees in the books of every business, asked as its owner; nothing means that they agree.
books() {
  psq "$1" -qAt -v ON_ERROR_STOP=1 <<'SQL'
do $check$
declare w record; v_detail text; v_all text := '';
begin
  for w in select id, name, created_by from public.workspaces order by id loop
    perform set_config('request.jwt.claims', json_build_object('sub', w.created_by::text, 'role', 'authenticated')::text, true);
    select string_agg(r."check" || ' ' || r.detail, '; ' order by r."check", r.detail) into v_detail from public.reconcile_workspace(w.id) r;
    v_all := v_all || coalesce(w.name || ': ' || v_detail || ' ', '');
  end loop;
  perform set_config('drill.books', v_all, false);
end
$check$;
select current_setting('drill.books');
SQL
}
# sound DATABASE LABEL: two businesses, books that agree, every record in its own business, and a new account gets its profile.
sound() {
  local said
  said="$(books "$1")" || fail "$2: could not ask the books"
  [ -z "$said" ] || fail "$2: the books do not agree: $said"
  [ "$(psq "$1" -At -c "select count(*) from public.workspaces where name like 'Restore %'")" = 2 ] || fail "$2: the two businesses are not there"
  python3 -B "$HERE/links_of_a_business.py" --psql "docker exec -i $C psql -U postgres -d $1" > "$OUT/links.log" 2>&1 \
    || { tail -5 "$OUT/links.log"; fail "$2: a record belongs to another business"; }
  said="$(psq "$1" -qAt -v ON_ERROR_STOP=1 -c "begin;
    insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
    values ('00000000-0000-4000-8000-00000000d003', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'broken-new@deskilo.test', '', now(), now(), now());
    select count(*) from public.profiles where id = '00000000-0000-4000-8000-00000000d003'; rollback;")" || fail "$2: nobody can sign up"
  [ "$said" = 1 ] || fail "$2: a new account got $said profiles"
}
# A booking of the owner of the first business, NUMBER weeks from now; it has a known id.
book() {
  psq "$1" -q -v ON_ERROR_STOP=1 -c "insert into public.reservations (id, workspace_id, seat_id, member_id, starts_at, ends_at)
    select ('00000000-0000-4000-8000-0000000b00' || lpad('$2', 2, '0'))::uuid, w.id, (select s.id from public.seats s where s.workspace_id = w.id limit 1), m.id,
           date_trunc('day', now()) + interval '$2 weeks 20 hours', date_trunc('day', now()) + interval '$2 weeks 21 hours'
      from public.workspaces w join public.members m on m.workspace_id = w.id where w.name = 'Restore A' limit 1" || fail "nobody can book on $1"
}
backup() { # STEP FOLDER DATABASE: its words in said, its exit in code
  code=0
  said="$(python3 -B "$HERE/backup.py" "$1" "$2" --psql "docker exec -i $C psql -U postgres -d $3" 2>&1)" || code=$?
}
# clock NAME: the seconds since the last call, kept for the table at the end.
last=$SECONDS
clock() { printf '%s|%s\n' "$1" "$((SECONDS - last))" >> "$WORK/times"; last=$SECONDS; }

# ---------------------------------------------------------------- the server before the upgrade
echo "--- the server: version $BASELINE, two businesses, $BOOKINGS bookings"
copy_of "$TEMPLATE" "$FIRST"
last=$SECONDS
run_files "$FIRST" 0 "$((10#$BASELINE))" first
clock "a new installation of version $BASELINE"
# Every server below is a copy of this one, and no later migration writes the row again.
psq "$FIRST" -q -v ON_ERROR_STOP=1 < "$HERE/calls_nobody.sql" || fail "the address of a real installation stayed"
copy_of "$FIRST" "$SERVER"
psq "$SERVER" -q -v ON_ERROR_STOP=1 < supabase/restore/seed.sql > "$OUT/seed.log" 2>&1 || { tail -5 "$OUT/seed.log"; fail "the seed does not fit version $BASELINE"; }
# An hour each, back from last year, so that no two meet: one that is there, at other hours.
asql -d "$SERVER" -q -v ON_ERROR_STOP=1 -v n="$BOOKINGS" <<'SQL' || fail "could not write the bookings"
set session_replication_role = replica;
insert into public.reservations
select (jsonb_populate_record(null::public.reservations, to_jsonb(r) || jsonb_build_object('id', gen_random_uuid(), 'starts_at', t, 'ends_at', t + interval '1 hour'))).*
  from (select r.* from public.reservations r join public.workspaces w on w.id = r.workspace_id where w.name = 'Restore A' order by r.starts_at limit 1) r
 cross join lateral (select date_trunc('year', now()) - interval '1 year' - g * interval '1 hour' as t from generate_series(1, :n) g) x;
SQL
sound "$SERVER" "the server before the upgrade"
last=$SECONDS
backup out "$WORK/old" "$SERVER"; [ "$code" = 0 ] || fail "no backup was made: $said"
clock "the backup"
say "$(head -1 <<< "$said")"
# What people do after the backup.
book "$SERVER" 2
psq "$SERVER" -q -v ON_ERROR_STOP=1 -c "insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period)
  select '00000000-0000-4000-8000-0000000b0099', w.id, m.id, 'credit', 'payment', 700, 'after the backup', to_char(now(), 'YYYY-MM')
    from public.workspaces w join public.members m on m.workspace_id = w.id where w.name = 'Restore A' limit 1" || fail "nobody can pay"
copy_of "$SERVER" "$STRAIGHT"

# ---------------------------------------------------------------- the upgrade breaks
echo "--- the upgrade: every migration breaks once"
# broken DATABASE FILE: the file with an error as its last statement; it has to stop there and not earlier.
broken() {
  emit "$2" "select 1 / 0 as interrupted_on_purpose;" | psq "$1" -q -v ON_ERROR_STOP=1 > "$OUT/broken.log" 2>&1 && fail "$(basename "$2") was to break and did not"
  grep -q 'division by zero' "$OUT/broken.log" || { tail -5 "$OUT/broken.log"; fail "$(basename "$2") broke before its end"; }
}
# A check that cannot fail proves nothing: this one keeps its first half.
printf 'create table public.half_of_it (id int);\ncommit;\nbegin;\n' > "$WORK/9999_keeps_its_half.sql"
whole "$SERVER" before
broken "$SERVER" "$WORK/9999_keeps_its_half.sql"
whole "$SERVER" half
diff -q "$WORK/before" "$WORK/half" >/dev/null && fail "a migration that keeps its first half was not found: the comparison proves nothing"
asql -d "$SERVER" -q -v ON_ERROR_STOP=1 -c "drop table public.half_of_it" || fail "could not take the half away"
say "a file that keeps its first half is found"

tried=0
previous="$((10#$BASELINE))"
stop=''
for f in $(files "$((10#$BREAK_AT - 1))" "$latest"); do stop="$f"; break; done
[ -n "$stop" ] || fail "there is no migration from $BREAK_AT on"
for f in $(files "$previous" "$(version_of "$stop")"); do
  broken "$SERVER" "$f"; whole "$SERVER" after
  same before after "something of $(basename "$f") stayed when it broke"
  tried=$((tried + 1))
  [ "$f" = "$stop" ] && break
  previous="$(version_of "$f")"
  run_files "$SERVER" "$((previous - 1))" "$previous" step
  whole "$SERVER" before
done
# The connection is cut while the file has done all its work and not yet said so.
{ printf "set application_name = 'broken_upgrade';\n"; emit "$stop" "set local application_name = 'broken_upgrade'; select pg_sleep(600);"; } \
  | psq "$SERVER" -q -v ON_ERROR_STOP=1 > "$OUT/cut.log" 2>&1 &
cut=$!
for _ in $(seq 300); do
  gone="$(asql -d postgres -At -c "select count(pg_terminate_backend(pid)) from pg_stat_activity where datname = '$SERVER' and wait_event = 'PgSleep'")"
  [ "$gone" = 1 ] && break; sleep .2
done
wait "$cut" && fail "the connection was to be cut and the migration ended"
[ "$gone" = 1 ] || { tail -5 "$OUT/cut.log"; fail "the migration never came to its end, so nothing was cut"; }
whole "$SERVER" cut
same before cut "something of $(basename "$stop") stayed when its connection was cut"
say "$tried migrations broken and $(basename "$stop") cut off: every row and definition as before"

echo "--- the server stands at version $previous, and works"
[ "$(marker "$SERVER")" = "$previous" ] || fail "the version reads '$(marker "$SERVER")', not $previous"
book "$SERVER" 3
sound "$SERVER" "the stopped server"
last=$SECONDS
backup out "$WORK/late" "$SERVER"; [ "$code" = 0 ] || fail "no backup of the stopped server was made: $said"
clock "the backup of the stopped server"

# ---------------------------------------------------------------- the three ways on
echo "--- an upgrade that was never broken, to compare with"
run_files "$STRAIGHT" "$((10#$BASELINE))" "$latest" straight
definitions "$STRAIGHT" "$WORK/straight.defs"
# ends DATABASE LABEL PRINT
ends() {
  [ "$(marker "$1")" = "$latest" ] || fail "$2: the version reads '$(marker "$1")', not $latest"
  definitions "$1" "$WORK/$3.defs"
  same straight.defs "$3.defs" "$2: not the same installation as after an upgrade that was never broken"
  sound "$1" "$2"
  records "$1" "$WORK/$3.records"
}

echo "--- go on: the same migration again, then the next ones"
v="$(version_of "$stop")"
rest="$(files "$v" "$latest" | tail -n "$NEWEST")"
# The migration that stopped, and those up to the newest ones.
upto="$latest"; [ -z "$rest" ] || upto="$(files 0 "$(($(version_of "$(head -1 <<< "$rest")") - 1))" | tail -1)"
run_files "$SERVER" "$((v - 1))" "$([ "$upto" = "$latest" ] && echo "$latest" || version_of "$upto")" on
whole "$SERVER" before
for f in $rest; do
  v="$(version_of "$f")"
  broken "$SERVER" "$f"; whole "$SERVER" after
  same before after "something of $(basename "$f") stayed when it broke"
  tried=$((tried + 1))
  run_files "$SERVER" "$((v - 1))" "$v" step
  whole "$SERVER" before
done
ends "$SERVER" "gone on" on
say "$tried of the $(files "$((10#$BASELINE))" "$latest" | grep -c '') migrations of the upgrade were broken once; version $latest, the same $(grep -c '' "$WORK/on.defs") definitions, nothing lost"

echo "--- lost, and only the old backup is there"
last=$SECONDS
copy_of "$FIRST" "$OLD"
backup in "$WORK/late" "$OLD"
[ "$code" = 1 ] && [[ "$said" == *"make a new one with the migrations of version $previous"* ]] || fail "a backup of version $previous went into version $BASELINE: exit $code: $said"
last=$SECONDS
backup in "$WORK/old" "$OLD"; [ "$code" = 0 ] || fail "the restore failed: $said"
clock "the backup comes in"
sound "$OLD" "the restored server, still version $BASELINE"
clock "the check of the restored server"
run_files "$OLD" "$((10#$BASELINE))" "$latest" old
clock "the upgrade to version $latest"
ends "$OLD" "restored from the old backup" old

echo "--- lost, and the stopped server could still be read"
copy_of "$FIRST" "$LATE"
run_files "$LATE" "$((10#$BASELINE))" "$previous" late-first
backup in "$WORK/late" "$LATE"; [ "$code" = 0 ] || fail "the restore of the late backup failed: $said"
run_files "$LATE" "$previous" "$latest" late
ends "$LATE" "restored from the late backup" late
backup in "$WORK/old" "$LATE"
[ "$code" = 1 ] || fail "a backup of version $BASELINE went into version $latest: exit $code: $said"

# ---------------------------------------------------------------- what is lost
echo "--- what is lost"
# missing PRINT: what the server that went on holds and this one does not, and the other way round.
missing() {
  LC_ALL=C comm -23 "$WORK/on.records" "$WORK/$1.records" > "$OUT/lost-$1.txt"
  LC_ALL=C comm -13 "$WORK/on.records" "$WORK/$1.records" > "$OUT/other-$1.txt"
  [ ! -s "$OUT/other-$1.txt" ] || { head -20 "$OUT/other-$1.txt"; fail "$1: $(grep -c '' "$OUT/other-$1.txt") records read otherwise than on the server that went on"; }
}
kinds() { cut -d' ' -f1 "$1" | LC_ALL=C sort | uniq -c | awk '{ printf "%s%s %s", (NR > 1 ? ", " : ""), $1, $2 }'; }
missing old; missing late
say "from the old backup: $(kinds "$OUT/lost-old.txt"), of $(grep -c '' "$WORK/on.records") records"
say "from the late backup: $(grep -c '' "$OUT/lost-late.txt") records"
# Two bookings and a payment came after the backup; each booking has its Event and its place in the history with it.
[ "$(kinds "$OUT/lost-old.txt")" = '2 events, 1 ledger_entries, 2 reservation_target_history, 2 reservations' ] \
  && [ "$(grep -cE ' 00000000-0000-4000-8000-0000000b00(02|03|99) ' "$OUT/lost-old.txt")" = 3 ] \
  || { head -20 "$OUT/lost-old.txt"; fail "the old backup lost something else than what came after it"; }
[ ! -s "$OUT/lost-late.txt" ] || { head -20 "$OUT/lost-late.txt"; fail "the late backup lost something"; }

echo "--- how long it took on this machine"
awk -F'|' '{ printf "  %5d s  %s\n", $2, $1 }' "$WORK/times"
back="$(awk -F'|' '$1 !~ /^the backup( of|$)/ { n += $2 } END { print n + 0 }' "$WORK/times")"
say "$(wc -c < "$WORK/old/rows.sql" | tr -d ' ') bytes of rows; from an empty project to the newest version with the rows in it: $back s"
# One working day, eight hours.
[ "$back" -lt 28800 ] || fail "the way back took $back s, longer than one working day"
echo "broken upgrade: $tried migrations broken and one cut off, three ways on, all as an upgrade that was never broken ($((SECONDS - began)) s)"
