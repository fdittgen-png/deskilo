#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# #1310 S1 — the restore nobody had ever run.
#
# OPERATIONS.md has documented the dump and the `psql -v ON_ERROR_STOP=1`
# restore since the day it was written, and nothing ever executed it. A
# backup procedure that has never been restored is a hope, not a recovery
# plan.
#
# Seed → dump → restore into a fresh database → prove the copy:
#
#   * every listed table holds rows, and the copy holds as many;
#   * `reconcile_workspace` is clean for BOTH workspaces in the copy —
#     invoice, ledger and match still agree after the round trip;
#   * the stock of the copy is the sum of its movements;
#   * the two workspaces are still two, and no record of one belongs to a
#     record of the other (a restore that merged tenants passes a row
#     count and fails this).
#
# And then, because a check that has only ever passed is indistinguishable
# from a check that does not look (#1338): the copy is deliberately
# damaged — one row deleted, one match broken, one stock movement
# changed, one reservation given a seat of the other workspace — and
# EACH has to be caught. The drill fails if its own
# failure cannot be provoked.
#
# It ends with how long the dump, the load and the checks took and the
# bytes each one handled: the number an operator plans a recovery with.
#
# Why everything runs through `docker exec` into the stack's own
# postgres container: the runner's client is older than the stack's
# server, and pg_dump refuses a server newer than itself. Dumping from
# inside the container makes the version question disappear, and lets
# the dump carry `auth` as well as `public` — a public-only dump cannot
# restore, because members reference auth.users.
set -uo pipefail

# #1641: an explicit mode creates its own disposable official local stacks.
# Dispatch before the legacy drill discovers or touches any running container.
if [ "${1:-}" = "--application" ]; then
  shift
  exec python3 -B "$(dirname "$0")/recovery/application.py" "$@"
fi

COPY_DB="${DESKILO_RESTORE_COPY_DB:-deskilo_restore_check}"
[[ "$COPY_DB" =~ ^[a-z][a-z0-9_]+$ ]] || exit 2
DUMP="$(mktemp -t deskilo-restore-XXXXXX)"

fail() { echo "::error::restore drill: $*"; exit 1; }

C="${DESKILO_RESTORE_CONTAINER:-$(docker ps --format '{{.Names}}' | grep -E '^supabase_db' | head -1)}"
[ -n "$C" ] || fail "the local stack's database container is not running"

src() { docker exec -i "$C" psql -U postgres -d postgres "$@"; }
copy() { docker exec -i "$C" psql -U postgres -d "$COPY_DB" "$@"; }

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

# No rows means the three legs agree. `reconcile_workspace` refuses
# anyone who may not see the finances, so each workspace is reconciled as
# its own owner, the way 22_reconciliation.sql does it.
reconcile() {
  copy -v ON_ERROR_STOP=1 -q -c "
do \$check\$
declare w record; v_detail text;
begin
  for w in select id, name, created_by from public.workspaces loop
    perform set_config('request.jwt.claims',
      json_build_object('sub', w.created_by::text, 'role', 'authenticated')::text, true);
    select string_agg(r.\"check\" || ' ' || r.detail, '; ')
      into v_detail from public.reconcile_workspace(w.id) r;
    if v_detail is not null then
      raise exception '% does not reconcile: %', w.name, v_detail;
    end if;
  end loop;
end
\$check\$;"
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

echo "--- dump"
SECONDS=0
docker exec "$C" pg_dump -U postgres -d postgres \
  --schema public --schema auth --no-owner --no-privileges > "$DUMP" \
  || fail "the dump failed"
[ -s "$DUMP" ] || fail "the dump is empty"
DUMP_SECONDS=$SECONDS
DUMP_BYTES=$(wc -c < "$DUMP" | tr -d ' ')

echo "--- restore into a fresh database"
SECONDS=0
src -q -c "drop database if exists $COPY_DB" -c "create database $COPY_DB" \
  || fail "could not create the copy"

# Whatever the source has installed, and where — asked rather than
# guessed, so a new extension never silently breaks the drill.
src -At -c "select distinct 'create schema if not exists ' || quote_ident(n.nspname) || ';'
              from pg_extension e join pg_namespace n on n.oid = e.extnamespace
             where e.extname <> 'plpgsql'" | copy -q >/dev/null 2>&1
src -At -c "select 'create extension if not exists ' || quote_ident(e.extname)
                || ' with schema ' || quote_ident(n.nspname) || ';'
              from pg_extension e join pg_namespace n on n.oid = e.extnamespace
             where e.extname <> 'plpgsql'" | copy -q >/dev/null 2>&1

# A brand-new database already has a `public` schema, and pg_dump emits
# `CREATE SCHEMA public;` for it — which stops the restore on its very
# first statement under ON_ERROR_STOP. Dropping `public` in the copy
# instead would be worse: an extension that lives there has to be created
# before the restore, and re-dropping the schema would take it along. So
# the one statement is filtered, and everything else stays strict.
grep -vx 'CREATE SCHEMA public;' "$DUMP" > "$DUMP.load" \
  || fail "could not prepare the dump for loading"

copy -v ON_ERROR_STOP=1 -q < "$DUMP.load" || fail "the restore failed"
LOAD_SECONDS=$SECONDS
LOAD_BYTES=$(wc -c < "$DUMP.load" | tr -d ' ')
SECONDS=0

AFTER="$(counts copy)" || fail "could not count the copy"
echo "copy:  $AFTER"
[ "$BEFORE" = "$AFTER" ] || fail "row counts differ — source [$BEFORE] copy [$AFTER]"

echo "--- the copy still reconciles, per workspace"
reconcile || fail "the copy does not reconcile"

TENANTS="$(copy -At -c "select count(*) from public.workspaces where name like 'Restore %'")"
[ "$TENANTS" = "2" ] || fail "expected the two seeded workspaces in the copy, found $TENANTS"
links || fail "the copy was not shown to keep every record in its own business"
DRIFT="$(stock_drift)" || fail "could not compare the stock of the copy with its movements"
[ "$DRIFT" = "0" ] || fail "$DRIFT stock balance(s) of the copy are not the sum of their movements"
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
if reconcile >/dev/null 2>&1; then
  fail "a match that disagrees with its ledger credit still reconciled clean — the reconciliation check proves nothing"
fi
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

src -q -c "drop database if exists $COPY_DB" >/dev/null 2>&1
rm -f "$DUMP" "$DUMP.load"
echo "restore drill:$AFTER, reconciled clean, stock equals its movements, tenants intact, damage detected"
echo "restore drill times: dump $DUMP_SECONDS s, $DUMP_BYTES bytes; load $LOAD_SECONDS s, $LOAD_BYTES bytes; check $CHECK_SECONDS s on a database of $CHECK_BYTES bytes"
