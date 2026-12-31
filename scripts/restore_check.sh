#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# #1310 S1 — the restore nobody had ever run.
#
# docs/guides/OPERATIONS.md says how an operator makes a backup by hand and
# brings it back: with scripts/backup.py, `out` and `in`. This drill does the
# same with the same commands. A backup procedure that has never been restored
# is a hope, not a recovery plan.
#
# Seed → out → a new installation → in → prove the copy:
#
#   * every listed table holds rows, and the copy holds as many;
#   * a backup of the copy is the backup it came from, line for line;
#   * `reconcile_workspace` is clean for BOTH workspaces, before and after —
#     invoice, ledger and match still agree after the round trip;
#   * the stock of the copy is the sum of its movements;
#   * the two workspaces are still two, and no record of one belongs to a
#     record of the other (a restore that merged tenants passes a row
#     count and fails this);
#   * a new account gets its profile, and a stranger sees no file: the
#     triggers on auth.users and the rules of storage.objects are in no
#     backup, they come from the migrations;
#   * what belongs to the new installation is still its own, and the owner
#     named in it before the rows came takes the ownership.
#
# What `in` has to refuse, before and after: the file of the CLI's default
# dump, which holds the schema and not one row; an installation of another
# version, or one that lacks a trigger the migrations make; and one that has
# a business already.
#
# And then, because a check that has only ever passed is indistinguishable
# from a check that does not look (#1338): the copy is deliberately
# damaged — one row deleted, one match broken, one stock movement
# changed, one reservation given a seat of the other workspace — and
# EACH has to be caught. The drill fails if its own
# failure cannot be provoked.
#
# It ends with how long `out`, `in` and the checks took and the bytes each
# one handled: the number an operator plans a recovery with.
#
# Why everything runs through `docker exec` into the stack's own
# postgres container: the runner's client is older than the stack's
# server, and pg_dump refuses a server newer than itself.
set -uo pipefail

# #1641: an explicit mode creates its own disposable official local stacks.
# Dispatch before the legacy drill discovers or touches any running container.
if [ "${1:-}" = "--application" ]; then
  shift
  exec python3 -B "$(dirname "$0")/recovery/application.py" "$@"
fi

COPY_DB="${DESKILO_RESTORE_COPY_DB:-deskilo_restore_check}"
[[ "$COPY_DB" =~ ^[a-z][a-z0-9_]+$ ]] || exit 2
WORK="$(mktemp -d -t deskilo-restore-XXXXXX)"
BACKUP="$WORK/backup"

fail() { echo "::error::restore drill: $*"; exit 1; }

C="${DESKILO_RESTORE_CONTAINER:-$(docker ps --format '{{.Names}}' | grep -E '^supabase_db' | head -1)}"
[ -n "$C" ] || fail "the local stack's database container is not running"

src() { docker exec -i "$C" psql -U postgres -d postgres "$@"; }
copy() { docker exec -i "$C" psql -U postgres -d "$COPY_DB" "$@"; }
# The superuser of the disposable stack, in the database named first.
admin() { local db=$1; shift; docker exec -i "$C" psql -U supabase_admin -d "$db" -qAt -v ON_ERROR_STOP=1 "$@"; }
# backup STEP FOLDER DATABASE: what an operator calls; its words in said, its exit in code.
backup() {
  code=0
  said="$(python3 -B "$(dirname "$0")/backup.py" "$1" "$2" --psql "docker exec -i $C psql -U postgres -d $3" 2>&1)" || code=$?
}
# refused LABEL WORDS: the last call said no with these words, and the copy still has no business.
refused() {
  [ "$code" = 1 ] && [[ "$said" == *"$2"* ]] || fail "$1: expected a refusal with '$2', got exit $code: $said"
  [ "$(copy -At -c 'select count(*) from public.workspaces')" = 0 ] || fail "$1: refused, and rows were written all the same"
  echo "refused as it has to be: $1"
}

cleanup() {
  local original_status=$?
  admin template1 -c "alter database postgres with allow_connections true" \
    -c "drop database if exists $COPY_DB with (force)" >/dev/null 2>&1
  rm -rf "$WORK"
  exit "$original_status"
}
trap cleanup EXIT

echo "--- seeding the fixture"
if [ "${DESKILO_RESTORE_SKIP_SEED:-0}" != "1" ]; then
  src -v ON_ERROR_STOP=1 -q < supabase/restore/seed.sql \
    || fail "the seed did not apply"
fi

TABLES="workspaces members levels offices desks seats reservations invoices ledger_entries invoice_matches
        services stock_movements stock_balances purchase_documents purchase_orders goods_deliveries counter_receipts"
# The rows of every listed table, as " table=rows ...", in the database the given function talks to.
counts() {
  local q="select ''"
  for t in $TABLES; do
    q="$q || ' $t=' || (select count(*) from public.$t)"
  done
  "$1" -At -v ON_ERROR_STOP=1 -c "$q"
}

# What disagrees in the books of every workspace of the database the given
# function talks to; nothing means the three legs agree. `reconcile_workspace`
# refuses anyone who may not see the finances, so each workspace is reconciled
# as its own owner, the way 22_reconciliation.sql does it.
books() {
  "$1" -qAt -v ON_ERROR_STOP=1 -c "
do \$check\$
declare w record; v_detail text; v_all text := '';
begin
  for w in select id, name, created_by from public.workspaces order by id loop
    perform set_config('request.jwt.claims',
      json_build_object('sub', w.created_by::text, 'role', 'authenticated')::text, true);
    select string_agg(r.\"check\" || ' ' || r.detail, '; ' order by r.\"check\", r.detail)
      into v_detail from public.reconcile_workspace(w.id) r;
    v_all := v_all || coalesce(w.name || ' does not reconcile: ' || v_detail || E'\\n', '');
  end loop;
  perform set_config('drill.books', v_all, false);
end
\$check\$;" -c "select current_setting('drill.books')"
}

# How many balances are not the sum of their movements, from both sides: a
# balance without its movements and a movement without its balance count too.
stock_drift() {
  copy -At -v ON_ERROR_STOP=1 -c "
    with moved as (
      select workspace_id, item_id, variant_id, lot_id, location_id, sum(quantity) as quantity from (
        select workspace_id, item_id, variant_id, lot_id, to_location_id as location_id, quantity from public.stock_movements
        union all
        select workspace_id, item_id, variant_id, lot_id, from_location_id, -quantity from public.stock_movements) m
      group by 1, 2, 3, 4, 5),
    kept as (
      select workspace_id, item_id, variant_id, lot_id, location_id, sum(quantity) as quantity
        from public.stock_balances group by 1, 2, 3, 4, 5)
    select count(*) from (
      select workspace_id, item_id, variant_id, lot_id, location_id from (
        select * from moved union all
        select workspace_id, item_id, variant_id, lot_id, location_id, -quantity from kept) d
      group by 1, 2, 3, 4, 5 having sum(quantity) <> 0) drift"
}

# Whether every record of the copy belongs to a record of its own business; exit 1 names the links that do not.
links() {
  python3 -B "$(dirname "$0")/links_of_a_business.py" --psql "docker exec -i $C psql -U postgres -d $COPY_DB"
}

BEFORE="$(counts src)" || fail "could not count the source"
echo "source:$BEFORE"
# Equal counts of nothing are equal too: a listed table without a row would pass without being restored.
case "$BEFORE " in
  *"=0 "*) fail "a listed table holds no row in the source, so its restore would prove nothing [$BEFORE]" ;;
esac

BOOKS="$(books src)" || fail "could not reconcile the source"
[ -z "$BOOKS" ] || fail "the source does not reconcile: $BOOKS"

echo "--- out"
SECONDS=0
backup out "$BACKUP" postgres
[ "$code" = 0 ] || fail "no backup was made: $said"
echo "$said"
DUMP_SECONDS=$SECONDS
DUMP_BYTES=$(wc -c < "$BACKUP/rows.sql" | tr -d ' ')

# The catalogue of this database is what the migrations made, so a copy of it
# without its accounts, businesses and files is a new installation of this version.
# Postgres copies only a database nobody is connected to; the services of the
# stack reconnect by themselves.
echo "--- a new installation"
admin template1 -c "drop database if exists $COPY_DB" \
  -c "alter database postgres with allow_connections false" \
  -c "select count(pg_terminate_backend(pid)) from pg_stat_activity where datname = 'postgres'" \
  -c "create database $COPY_DB template postgres strategy file_copy owner postgres" \
  -c "insert into pg_db_role_setting select c.oid, s.setrole, s.setconfig
        from pg_db_role_setting s join pg_database d on d.oid = s.setdatabase, pg_database c
       where d.datname = 'postgres' and c.datname = '$COPY_DB'" \
  -c "alter database postgres with allow_connections true" >/dev/null \
  || fail "could not make the new installation"
admin "$COPY_DB" -c "begin; set local client_min_messages = warning; set local session_replication_role = replica;
  truncate public.workspaces, auth.users, storage.objects cascade;
  update public.installation_identity set installation_id = gen_random_uuid();
  delete from public.push_config;
  insert into public.push_config (id, functions_url, anon_key) values (true, 'https://new.example.org/functions/v1', 'its own');
  commit;" >/dev/null || fail "could not empty the new installation"
# What an operator does in it before the rows come: says who may take the
# ownership, and what the installation is for. The second is an entry in the
# list of its decisions, so its counter is ahead of the one of the old one.
admin "$COPY_DB" -c "update public.installation_identity set roles = array['personal_home', 'workspace_host'];
  select public.operator_record_instance_owner_claim('restore-a@deskilo.test');
  select public.operator_set_installation_roles(array['workspace_host'])" >/dev/null \
  || fail "could not name the owner of the new installation"
# What the installation calls its own: who it is, where its functions are, who
# may take the ownership, and where the list of its decisions goes on.
own() {
  "$1" -At -v ON_ERROR_STOP=1 -c "
    select i.installation_id || ' ' || p.functions_url
        || ' owner: ' || (select coalesce(string_agg(email, ' '), 'nobody') from public.instance_owner_claims)
        || ' list: ' || (select concat_ws(' ', last_value, is_called) from public.database_authority_audit_id_seq)
      from public.installation_identity i, public.push_config p"
}
OWN="$(own copy)" || fail "could not ask the new installation who it is"
[ "$OWN" != "$(own src)" ] || fail "the new installation is the old one, so it cannot show that it stays itself"

echo "--- what in refuses"
# The default dump of the CLI, as the guide once named it for a backup.
if command -v supabase >/dev/null; then
  supabase db dump --db-url "postgresql://postgres:postgres@$(docker port "$C" 5432/tcp | head -1 | sed 's/^0\.0\.0\.0/127.0.0.1/')/postgres" \
    --file "$WORK/default.sql" >/dev/null 2>&1 || fail "the CLI made no default dump"
else
  docker exec "$C" pg_dump -U postgres -d postgres --schema-only --schema public > "$WORK/default.sql" || fail "no dump of the schema was made"
fi
grep -q 'CREATE TABLE' "$WORK/default.sql" || fail "the default dump has no table, so refusing it would prove nothing"
backup in "$WORK/default.sql" "$COPY_DB"
refused "the default dump of the CLI" "holds the schema only"
copy -q -c "update public.deskilo_schema_version set version = version - 1"
backup in "$BACKUP" "$COPY_DB"
refused "an installation of another version" "make a new one with the migrations of version"
copy -q -c "update public.deskilo_schema_version set version = version + 1"
admin "$COPY_DB" -c "alter trigger on_auth_user_created on auth.users rename to gone"
backup in "$BACKUP" "$COPY_DB"
refused "an installation without the trigger that makes a profile" "the trigger on_auth_user_created on auth.users"
admin "$COPY_DB" -c "alter trigger gone on auth.users rename to on_auth_user_created"

echo "--- in"
SECONDS=0
backup in "$BACKUP" "$COPY_DB"
[ "$code" = 0 ] || fail "the restore failed: $said"
echo "$said"
LOAD_SECONDS=$SECONDS
LOAD_BYTES=$DUMP_BYTES
SECONDS=0

AFTER="$(counts copy)" || fail "could not count the copy"
echo "copy:  $AFTER"
[ "$BEFORE" = "$AFTER" ] || fail "row counts differ — source [$BEFORE] copy [$AFTER]"

echo "--- the copy is the backup, line for line"
backup out "$WORK/again" "$COPY_DB"
[ "$code" = 0 ] || fail "no backup of the copy was made: $said"
# The word pg_dump keeps psql from reading commands with is another one each time.
diff <(grep -av '^\\\(un\)\?restrict ' "$BACKUP/rows.sql") <(grep -av '^\\\(un\)\?restrict ' "$WORK/again/rows.sql") >/dev/null \
  || fail "a backup of the copy is not the backup it came from"
NOW="$(own copy)" || fail "could not ask the restored installation who it is"
[ "$NOW" = "$OWN" ] || fail "the new installation took over what belongs to the old one: [$NOW] was [$OWN]"
backup in "$BACKUP" "$COPY_DB"
[ "$code" = 1 ] && [[ "$said" == *"only into a new installation"* ]] || fail "a second in was not refused: exit $code: $said"

echo "--- the copy still reconciles, per workspace"
AGAIN="$(books copy)" || fail "could not reconcile the copy"
[ "$AGAIN" = "$BOOKS" ] || fail "the copy does not reconcile: $AGAIN"

TENANTS="$(copy -At -c "select count(*) from public.workspaces where name like 'Restore %'")"
[ "$TENANTS" = "2" ] || fail "expected the two seeded workspaces in the copy, found $TENANTS"
links || fail "the copy was not shown to keep every record in its own business"
DRIFT="$(stock_drift)" || fail "could not compare the stock of the copy with its movements"
[ "$DRIFT" = "0" ] || fail "$DRIFT stock balance(s) of the copy are not the sum of their movements"
# A file for each workspace, seen by its owner and by an account that signs up
# in the copy: the profile of the new account, the file of the owner, no file
# of the stranger. All of it is undone.
MIGRATED="$(copy -qAt -v ON_ERROR_STOP=1 -c "begin;
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  values ('00000000-0000-4000-8000-00000000d003', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'restore-new@deskilo.test', '', now(), now(), now());
  insert into storage.objects (bucket_id, name) select 'floor-plans', id || '/plan.png' from public.workspaces where name like 'Restore %';
  select 'profile ' || count(*) from public.profiles where id = '00000000-0000-4000-8000-00000000d003';
  select set_config('request.jwt.claims', json_build_object('sub', created_by, 'role', 'authenticated')::text, true) is null
    from public.workspaces where name = 'Restore A';
  set local role authenticated;
  select 'owner ' || count(*) from storage.objects;
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-4000-8000-00000000d003', 'role', 'authenticated')::text, true) is null;
  select 'stranger ' || count(*) from storage.objects;
  rollback;" | grep -v '^f$' | tr '\n' ' ')" || fail "could not ask as a new account"
[ "$MIGRATED" = "profile 1 owner 1 stranger 0 " ] || fail "a new account, its profile and the files: $MIGRATED"
echo "new account in the copy: $MIGRATED"
# The one named before the rows came is an account of the backup, and takes the
# ownership: the next entry in the list, under a number of its own. Undone too.
CLAIMED="$(copy -qAt -v ON_ERROR_STOP=1 -c "begin;
  select set_config('request.jwt.claims', json_build_object('sub', id, 'role', 'authenticated')::text, true) is null
    from auth.users where email = 'restore-a@deskilo.test';
  set local role authenticated;
  select public.claim_instance_ownership() ->> 'status';
  rollback;" | grep -v '^f$')" || fail "nobody can take the ownership of the restored installation"
[ "$CLAIMED" = "claimed" ] || fail "the ownership of the restored installation: $CLAIMED"
echo "ownership of the copy: $CLAIMED by the one named before the rows came"
CHECK_SECONDS=$SECONDS
CHECK_BYTES="$(copy -At -c "select pg_database_size(current_database())")" || fail "could not measure the copy"

# ---------------------------------------------------------------- #1338
# The drill made to fail, on the copy that is about to be dropped.
echo "--- and the drill detects damage"

copy -q -c "delete from public.reservations
             where id = (select id from public.reservations order by starts_at limit 1)" \
  >/dev/null || fail "could not delete a row for the loss check"
DAMAGED="$(counts copy)" || fail "could not count the damaged copy"
[ "$DAMAGED" != "$BEFORE" ] \
  || fail "a deliberately deleted row left the counts unchanged — the count check proves nothing"
echo "row loss detected: [$DAMAGED] differs from [$BEFORE]"

copy -q -c "update public.invoice_matches set paid_cents = paid_cents + 100" \
  >/dev/null || fail "could not break a match for the reconciliation check"
[ -n "$(books copy)" ] \
  || fail "a match that disagrees with its ledger credit still reconciled clean — the reconciliation check proves nothing"
echo "broken match detected: reconciliation refused it"

# A posted movement is insert-only: only with its triggers off can the copy hold a wrong one.
copy -q -v ON_ERROR_STOP=1 -c "alter table public.stock_movements disable trigger user" \
  -c "update public.stock_movements set quantity = quantity + 1
       where id = (select id from public.stock_movements order by id limit 1)" \
  >/dev/null || fail "could not change a movement for the stock check"
DRIFT="$(stock_drift)" || fail "could not compare the damaged stock with its movements"
[ "$DRIFT" != "0" ] \
  || fail "a changed movement still equals its balances — the stock check proves nothing"
echo "changed movement detected: $DRIFT balance(s) are not the sum of their movements"

copy -q -v ON_ERROR_STOP=1 -c "alter table public.reservations disable trigger user" \
  -c "update public.reservations r
         set seat_id = (select s.id from public.seats s where s.workspace_id <> r.workspace_id order by s.id limit 1)
       where id = (select id from public.reservations where seat_id is not null order by id limit 1)" \
  >/dev/null || fail "could not give a reservation a seat of the other workspace"
FOUND="$(links)"
[ $? = 1 ] && [[ "$FOUND" == *"reservations.seat_id -> seats: 1"* ]] \
  || fail "a reservation with a seat of the other workspace was not found — the check of the links proves nothing"
echo "record of another business detected: reservations.seat_id -> seats"

echo "restore drill:$AFTER, reconciled clean, stock equals its movements, tenants intact, damage detected"
echo "restore drill times: out $DUMP_SECONDS s, $DUMP_BYTES bytes; in $LOAD_SECONDS s, $LOAD_BYTES bytes; check $CHECK_SECONDS s on a database of $CHECK_BYTES bytes"
