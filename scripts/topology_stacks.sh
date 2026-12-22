#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# #2561 C2 -- the physical topology fixture: P (personal), W-A and W-B
# (workspace) as three separate Supabase stacks, each with its own
# Postgres, Auth and Storage containers, project id, ports, data volumes
# and JWT secret.
#
#   W-A  the job's one replayed stack (.github/actions/local-stack, no
#        workdir); the ordinary database disciplines share it.
#   P    a stack of its own, started by the same action with a workdir.
#   W-B  a second stack of its own, likewise.
#
# This script never starts a stack (test/lint/local_stack_harness_test.dart
# keeps every start in the composite action). It prepares the two
# project directories, seeds the minimal fixtures through each stack's
# own Auth admin API and database, writes the target descriptor the Dart
# consumer reads, and stops what it prepared.
#
#   prepare   project directories for P and W-B (distinct ids, ports, secrets)
#   seed      users (two at P), the equal-id workspace at W-A and W-B, one reservation each,
#             a second member of it at W-A (SEP-05), and at W-A the
#             invoice-preview fixture (#2585: a member, a stranger of
#             another workspace, seeded money), and at W-A and W-B the
#             booking fixture (#4159: equal local ids, a member who books,
#             one who does not see the rented room); at P the directory fixture
#             (#2472 C2): three more accounts, W-A and W-B enrolled, their
#             membership facts and one group without a message
#   down      restore any fault, stop P and W-B, remove the W-A fixture rows
#   fault <stall|block|restore> <p|wa|wb|w|all>
#             #2561 L2 -- a physical fault on a stack's API gateway (its
#             Kong container, the one door to its Auth, REST and Storage):
#             stall  docker pause: connections are accepted, nothing answers
#                    until restore (a hung host, SEP-R4/R11)
#             block  docker stop: every connection is refused at once (the
#                    host is unreachable, SEP-R3)
#             restore unpause or start it again, and wait until it answers
#             w is W-A and W-B; all is the three. TOPOLOGY_DRY_RUN=1 prints
#             the checks and docker commands instead of running them.
#   facts <fresh|lapse> <wa|wb|w>
#             #2472 C2 -- at P, the membership facts the named workspace
#             installation asserted: lapse moves their deadline into the
#             past, as when that host stopped re-asserting them (it is
#             offline) and the deadline passed; fresh asserts them again.
#             Always a newer revision, so the fact guard admits it.
#
# Every operation names its target explicitly and refuses anything that is
# not a disposable local stack of this job. The descriptor holds the local
# stacks' throwaway keys and is never uploaded.
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD
DIR=${TOPOLOGY_DIR:-${RUNNER_TEMP:-/tmp}/deskilo-topology}
FILE=$DIR/topology.json
PASSWORD='Topology-2026-fixture'
# Equal local workspace id on W-A and W-B: the collision the harness exists for.
WS=00000000-0000-4000-8000-0000000e0001
# #2472 C2 -- the group the directory account A is in, with no message.
GROUP=00000000-0000-4000-8000-0000000e2472
# Port bases of the two prepared stacks: db shadow = base, API = base + 1,
# db = base + 2. The fault mode finds their gateways by the same numbers.
P_BASE=54420
WB_BASE=54520

fail() { echo "::error::topology: $*"; exit 1; }
say() { printf '  %s\n' "$*"; }

# status <workdir|-> -> KEY="value" lines of one stack
status() {
  if [ "$1" = - ]; then supabase status -o env; else supabase status --workdir "$1" -o env; fi
}
val() { sed -n "s/^$1=\"\(.*\)\"$/\1/p"; }

# A target is local and disposable or it is refused, before any seed.
local_only() {
  case "$1" in
    http://127.0.0.1:*|http://localhost:*) ;;
    *) fail "refusing $2: $1 is not a local stack of this job" ;;
  esac
}

# An ES256 signing key (a JWK set of one) from openssl alone.
new_signing_key() {
  local pem; pem=$(mktemp)
  openssl ecparam -name prime256v1 -genkey -noout -out "$pem" || return 1
  python3 - "$pem" "$1" <<'PY' || { rm -f "$pem"; return 1; }
import base64, json, re, subprocess, sys, uuid
text = subprocess.run(['openssl', 'ec', '-in', sys.argv[1], '-text', '-noout'],
                      capture_output=True, text=True, check=True).stdout
def block(name):
    m = re.search(name + r':\s*((?:[0-9a-f]{2}:?\s*)+)', text)
    return bytes.fromhex(re.sub(r'[^0-9a-f]', '', m.group(1)))
d = block('priv').lstrip(b'\x00').rjust(32, b'\x00')
pub = block('pub')
assert pub[0] == 4 and len(pub) == 65, 'unexpected public key'
b64 = lambda b: base64.urlsafe_b64encode(b).rstrip(b'=').decode()
jwk = {'kty': 'EC', 'kid': str(uuid.uuid4()), 'use': 'sig', 'key_ops': ['sign', 'verify'],
       'alg': 'ES256', 'ext': True, 'crv': 'P-256', 'd': b64(d), 'x': b64(pub[1:33]), 'y': b64(pub[33:])}
json.dump([jwk], open(sys.argv[2], 'w'))
PY
  rm -f "$pem"
}

prepare() {
  rm -rf "$DIR"
  mkdir -p "$DIR"
  for spec in p:$P_BASE wb:$WB_BASE; do
    name=${spec%%:*}; base=${spec##*:}
    mkdir -p "$DIR/$name/supabase"
    ln -s "$ROOT/supabase/migrations" "$DIR/$name/supabase/migrations"
    cat > "$DIR/$name/supabase/config.toml" <<TOML
project_id = "deskilo_topology_$name"

[db]
port = $((base + 2))
shadow_port = $base
major_version = 17

[db.migrations]
enabled = true

[auth]
enabled = true
site_url = "http://127.0.0.1:3000"
enable_signup = true
jwt_secret = "$(openssl rand -hex 32)"
signing_keys_path = "./signing_keys.json"

[auth.email]
enable_signup = true
enable_confirmations = true

[storage]
enabled = true

[api]
enabled = true
port = $((base + 1))
schemas = ["public"]
extra_search_path = ["public", "extensions"]

[studio]
enabled = false

[inbucket]
enabled = false

[analytics]
enabled = false

[realtime]
enabled = false

[edge_runtime]
enabled = false
TOML
    # The CLI signs user tokens with a signing key it ships as a default,
    # so a secret alone leaves every local stack accepting the others'
    # tokens (run 39015390424). Each stack gets a key of its own.
    new_signing_key "$DIR/$name/supabase/signing_keys.json" || fail "$name: no signing key could be generated"
  done
  say "prepared P and W-B under $DIR"
}

set_roles() { # db roles stack-name
  psql "$1" -qtAX -v ON_ERROR_STOP=1 -c "select public.operator_set_installation_roles('$2')" >/dev/null \
    || fail "$3: installation roles $2"
}

mkuser() { # api service email -> user id
  curl -sf -X POST "$1/auth/v1/admin/users" -H "apikey: $2" -H "Authorization: Bearer $2" \
    -H 'Content-Type: application/json' \
    -d "{\"email\":\"$3\",\"password\":\"$PASSWORD\",\"email_confirm\":true}" \
    | python3 -c 'import json,sys; print(json.load(sys.stdin)["id"])'
}

# seed_workspace <db> <suffix a|b> <owner id> <timezone> <currency> -> window start, ISO UTC
seed_workspace() {
  local db=$1 x=$2 owner=$3 tz=$4 cur=$5
  psql "$db" -qX -v ON_ERROR_STOP=1 >/dev/null <<SQL || return 1
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by)
values ('$WS', 'Topology $x', 'FR', '$cur', '$tz', '$owner');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin)
values ('0000000e-0${x}02-4000-8000-0000000e0${x}02', '$WS', '$owner', true, true);
insert into public.levels (id, workspace_id, name)
values ('0000000e-0${x}05-4000-8000-0000000e0${x}05', '$WS', 'Ground');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h)
values ('0000000e-0${x}06-4000-8000-0000000e0${x}06', '$WS',
        '0000000e-0${x}05-4000-8000-0000000e0${x}05', 'Room', 0, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h)
values ('0000000e-0${x}07-4000-8000-0000000e0${x}07', '$WS',
        '0000000e-0${x}06-4000-8000-0000000e0${x}06', 1, 1, 4, 2);
insert into public.seats (id, workspace_id, desk_id, x, y)
values ('0000000e-0${x}03-4000-8000-0000000e0${x}03', '$WS',
        '0000000e-0${x}07-4000-8000-0000000e0${x}07', 1, 1);
SQL
  psql "$db" -qtAX -v ON_ERROR_STOP=1 <<SQL | head -1
with r as (
  insert into public.reservations (id, workspace_id, member_id, seat_id, starts_at, ends_at)
  values ('0000000e-0${x}0a-4000-8000-0000000e0${x}0a', '$WS',
          '0000000e-0${x}02-4000-8000-0000000e0${x}02',
          '0000000e-0${x}03-4000-8000-0000000e0${x}03',
          date_trunc('day', now()) + interval '1 day 9 hours',
          date_trunc('day', now()) + interval '1 day 13 hours')
  returning starts_at)
select to_char(starts_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') from r;
SQL
}

# The invoice-preview fixture (#2585), W-A only: a workspace of its own, one
# member with money written here as plain numbers (35.00 fee + 10.00 supply
# in 2026-09; 35.00 fee - 50.00 advance in 2026-08; nothing before they
# joined), independent of the Dart decoder and of the SQL that computes it.
PWS=00000000-0000-4000-8000-000000258501
PMEMBER=00000000-0000-4000-8000-000000258502
seed_preview() { # db owner id, member id
  psql "$1" -qX -v ON_ERROR_STOP=1 >/dev/null <<SQL || return 1
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by,
                               street, city, postal_code, vat_regime, vat_id, feature_flags)
values ('$PWS', 'Preview 2585', 'FR', 'EUR', 'Europe/Paris', '$2', '1 rue du Pilote', 'Pezenas',
        '34120', 'vat_registered', 'FR12345678901', '{"invoicing":true,"numberSequences":true}');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now() where id = '$PWS';
insert into public.members (workspace_id, user_id, is_owner, is_admin, joined_at)
values ('$PWS', '$2', true, true, '2026-01-01');
insert into public.members (id, workspace_id, user_id, subscription_pct, joined_at, customer_capacity)
values ('$PMEMBER', '$PWS', '$3', 1, '2026-01-01', 'consumer');
insert into public.vat_rates (workspace_id, label, percent, is_default) values ('$PWS', 'Synthetic standard', 20, true);
delete from public.fee_bands where workspace_id = '$PWS';
insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents)
values ('$PWS', 0, 100, 3500, 1000);
update public.profiles set first_name = 'Synthetic', last_name = 'Client', country_code = 'FR',
       street = '2 rue du Test', city = 'Pezenas', postal_code = '34120' where id = '$3';
insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, vat_percent)
values ('$PWS', '$PMEMBER', 'charge', 'adjustment', 1000, 'Zero-rated supply', '2026-09', 0);
insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period)
values ('$PWS', '$PMEMBER', 'credit', 'payment', 5000, 'Advance', '2026-08');
-- The receipts fixture (#2585 C2): months nothing else reads. 35.00 fee +
-- 4.50 zero-rated supply = 3950 (2026-07), 35.00 + 3.00 = 3800 (2026-06),
-- the fee alone = 3500 (2026-05); regrouped 06 + 05 = 7300.
insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period)
values ('$PWS', '$PMEMBER', 'charge', 'adjustment', 450, 'Receipt supply July', '2026-07'),
       ('$PWS', '$PMEMBER', 'charge', 'adjustment', 300, 'Receipt supply June', '2026-06');
update public.workspaces set feature_flags = feature_flags || '{"invoiceSettlement":true}'::jsonb where id = '$PWS';
SQL
}

# #4159 -- the booking fixture, W-A and W-B alike, with EQUAL local ids: a
# workspace open all day with an owner, a member M who books, a member N who
# does not see the rented room, an own seat, a seat of a rented external room
# that only M may see, and tomorrow's 14:00-15:00 of the own seat already held
# by N on the fifth day. Prints the local 10:00 of each of the next five days
# as ISO UTC, in the workspace's own time zone, so no test computes a clock
# hour itself and no two scenarios share a day (no daily limit is exercised).
BWS=00000000-0000-4000-8000-000000415910
BSEAT=00000000-0000-4000-8000-000000415951
BRENTED=00000000-0000-4000-8000-000000415952
BMEMBER=00000000-0000-4000-8000-000000415971
BOTHER=00000000-0000-4000-8000-000000415972
seed_booking() { # db tz owner m n -> five local 10:00s, ISO UTC, |-joined
  local db=$1 tz=$2
  psql "$db" -qX -v ON_ERROR_STOP=1 >/dev/null <<SQL || return 1
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions)
values ('$BWS', 'Booking 4159', 'FR', 'EUR', '$tz', '$3', '{"externalRooms": true}',
        '{"member": ["makeReservations"], "admin": ["manageReservations", "makeReservations"]}');
update public.workspaces set booking_rules = coalesce(booking_rules, '{}'::jsonb)
  || '{"open_weekdays": [1, 2, 3, 4, 5, 6, 7], "work_start_minutes": 0, "work_end_minutes": 1440}'::jsonb
 where id = '$BWS';
insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
values ('$BWS', '$3', true, true, 'active', '2026-01-01');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values ('$BMEMBER', '$BWS', '$4', false, false, 'active', '2026-01-01'),
       ('$BOTHER', '$BWS', '$5', false, false, 'active', '2026-01-01');
insert into public.levels (id, workspace_id, name, sort_order, kind)
values ('00000000-0000-4000-8000-000000415921', '$BWS', 'Ground', 0, 'own'),
       ('00000000-0000-4000-8000-000000415922', '$BWS', 'Next door', 1, 'external');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h)
values ('00000000-0000-4000-8000-000000415931', '$BWS', '00000000-0000-4000-8000-000000415921', 'Open space', 0, 0, 10, 10),
       ('00000000-0000-4000-8000-000000415932', '$BWS', '00000000-0000-4000-8000-000000415922', 'Studio', 0, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, name, x, y, w, h)
values ('00000000-0000-4000-8000-000000415941', '$BWS', '00000000-0000-4000-8000-000000415931', 'D1', 0, 0, 2, 1),
       ('00000000-0000-4000-8000-000000415942', '$BWS', '00000000-0000-4000-8000-000000415932', 'D2', 0, 0, 2, 1);
insert into public.seats (id, workspace_id, desk_id, name, x, y)
values ('$BSEAT', '$BWS', '00000000-0000-4000-8000-000000415941', 'S1', 0, 0),
       ('$BRENTED', '$BWS', '00000000-0000-4000-8000-000000415942', 'S2', 0, 0);
insert into public.suppliers (id, workspace_id, supplier_number, name)
values ('00000000-0000-4000-8000-000000415961', '$BWS', 'SUP-4159', 'Next door');
insert into public.room_rentals (id, workspace_id, office_id, supplier_id, available_from, currency, status)
values ('00000000-0000-4000-8000-000000415962', '$BWS', '00000000-0000-4000-8000-000000415932',
        '00000000-0000-4000-8000-000000415961', '2026-01-01', 'EUR', 'active');
insert into public.room_rental_audience (workspace_id, rental_id, member_id)
values ('$BWS', '00000000-0000-4000-8000-000000415962', '$BMEMBER');
insert into public.reservations (workspace_id, member_id, seat_id, starts_at, ends_at, status, space_label)
values ('$BWS', '$BOTHER', '$BSEAT',
        ((current_date + 5)::timestamp + time '10:00') at time zone '$tz',
        ((current_date + 5)::timestamp + time '11:00') at time zone '$tz', 'reserved', 'S1');
SQL
  psql "$db" -qtAX -v ON_ERROR_STOP=1 <<SQL | head -1
select string_agg(to_char(((current_date + d)::timestamp + time '10:00') at time zone '$tz'
                          at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), '|' order by d)
  from generate_series(1, 5) d;
SQL
}

# #2472 C2 -- the directory fixture at P, as the facts flow leaves it: W-A
# and W-B enrolled (operator_enrol_installation; the origin is a label, P
# never calls it for the directory), and the facts membership_fact_apply
# stores (274 seeds the same shape; 273 proves the apply). The business lists its
# members (members_directory, carried by the fact: 0878), as a workspace that shows its
# directory does. A and B are
# co-members of the workspace at W-A; A and C of the workspace with the
# SAME local id at W-B. A is in one group that has no message.
seed_directory() { # db api wa-installation wb-installation a b c
  psql "$1" -qX -v ON_ERROR_STOP=1 >/dev/null <<SQL || return 1
select public.operator_enrol_installation('$3', 'https://w-a.topology.test',
  'sb_publishable_topology_w_a_key', array['workspace_host'], array['workspace@1']);
select public.operator_enrol_installation('$4', 'https://w-b.topology.test',
  'sb_publishable_topology_w_b_key', array['workspace_host'], array['workspace@1']);
insert into public.membership_facts (user_id, network_id, issuer, source_installation_id,
  revision, status, asserted_at, valid_until, enrolment_epoch, event_id, workspace_name,
  members_directory)
select v.u, e.installation_id::text || ':$WS', '$2/auth/v1', e.installation_id,
       1, 'active', now(), now() + interval '2 hours', e.enrolled_at, gen_random_uuid(), v.name, true
  from (values ('$5'::uuid, 'https://w-a.topology.test', 'Topology a'),
               ('$6'::uuid, 'https://w-a.topology.test', 'Topology a'),
               ('$5'::uuid, 'https://w-b.topology.test', 'Topology b'),
               ('$7'::uuid, 'https://w-b.topology.test', 'Topology b')) v(u, origin, name)
  join public.enrolled_installations e on e.origin = v.origin;
insert into public.account_groups (id, title, announce_only, created_by)
values ('$GROUP', 'Topology group', false, '$6');
insert into public.account_group_members (group_id, user_id, is_admin, left_at)
values ('$GROUP', '$5', false, null);
SQL
}

seed() {
  [ -d "$DIR/p" ] && [ -d "$DIR/wb" ] || fail "prepare has not run: $DIR"
  local run=$$
  declare -A API ANON SERVICE DB
  for spec in wa:- p:"$DIR/p" wb:"$DIR/wb"; do
    name=${spec%%:*}; wd=${spec#*:}
    out=$(status "$wd") || fail "$name: no running stack (supabase status failed)"
    API[$name]=$(val API_URL <<<"$out"); ANON[$name]=$(val ANON_KEY <<<"$out")
    SERVICE[$name]=$(val SERVICE_ROLE_KEY <<<"$out"); DB[$name]=$(val DB_URL <<<"$out")
    [ -n "${API[$name]}" ] && [ -n "${ANON[$name]}" ] && [ -n "${SERVICE[$name]}" ] && [ -n "${DB[$name]}" ] \
      || fail "$name: supabase status reports an incomplete stack"
    local_only "${API[$name]}" "$name"
  done
  [ "${API[wa]}" != "${API[p]}" ] && [ "${API[wa]}" != "${API[wb]}" ] && [ "${API[p]}" != "${API[wb]}" ] \
    || fail "two roles share one API address: ${API[wa]} ${API[p]} ${API[wb]}"

  # #2561 L1 -- what each stack IS. P becomes a personal home through the
  # operator function itself (its success path on an installation that holds
  # nothing); the two hosts state the combined default explicitly. The Dart
  # consumer reads the roles back from each database and each descriptor.
  set_roles "${DB[p]}" '{personal_home}' P
  set_roles "${DB[wa]}" '{personal_home,workspace_host}' W-A
  set_roles "${DB[wb]}" '{personal_home,workspace_host}' W-B

  p_user=$(mkuser "${API[p]}" "${SERVICE[p]}" "topology-p-$run@deskilo.test") || fail "P: user"
  # #2561 L2 -- the account the person switches to at P (SEP-R11).
  p2_user=$(mkuser "${API[p]}" "${SERVICE[p]}" "topology-p2-$run@deskilo.test") || fail "P: second user"
  a_user=$(mkuser "${API[wa]}" "${SERVICE[wa]}" "topology-a-$run@deskilo.test") || fail "W-A: user"
  a_stranger=$(mkuser "${API[wa]}" "${SERVICE[wa]}" "topology-a-stranger-$run@deskilo.test") || fail "W-A: stranger"
  b_user=$(mkuser "${API[wb]}" "${SERVICE[wb]}" "topology-b-$run@deskilo.test") || fail "W-B: user"
  # SEP-05 -- another member of the same workspace at W-A: the account a
  # restored app may come back as on the same target.
  a_peer=$(mkuser "${API[wa]}" "${SERVICE[wa]}" "topology-a-peer-$run@deskilo.test") || fail "W-A: peer"
  # #2472 C2 -- the directory's accounts at P.
  d_a=$(mkuser "${API[p]}" "${SERVICE[p]}" "topology-dir-a-$run@deskilo.test") || fail "P: directory A"
  d_b=$(mkuser "${API[p]}" "${SERVICE[p]}" "topology-dir-b-$run@deskilo.test") || fail "P: directory B"
  d_c=$(mkuser "${API[p]}" "${SERVICE[p]}" "topology-dir-c-$run@deskilo.test") || fail "P: directory C"

  # #4159 -- the booking fixture's accounts, one set per stack.
  bk_wa_owner=$(mkuser "${API[wa]}" "${SERVICE[wa]}" "booking-wa-owner-$run@deskilo.test") || fail "W-A: booking owner"
  bk_wa_member=$(mkuser "${API[wa]}" "${SERVICE[wa]}" "booking-wa-member-$run@deskilo.test") || fail "W-A: booking member"
  bk_wa_other=$(mkuser "${API[wa]}" "${SERVICE[wa]}" "booking-wa-other-$run@deskilo.test") || fail "W-A: booking other"
  bk_wb_owner=$(mkuser "${API[wb]}" "${SERVICE[wb]}" "booking-wb-owner-$run@deskilo.test") || fail "W-B: booking owner"
  bk_wb_member=$(mkuser "${API[wb]}" "${SERVICE[wb]}" "booking-wb-member-$run@deskilo.test") || fail "W-B: booking member"
  bk_wb_other=$(mkuser "${API[wb]}" "${SERVICE[wb]}" "booking-wb-other-$run@deskilo.test") || fail "W-B: booking other"
  pv_owner=$(mkuser "${API[wa]}" "${SERVICE[wa]}" "preview-owner-$run@deskilo.test") || fail "W-A: preview owner"
  pv_member=$(mkuser "${API[wa]}" "${SERVICE[wa]}" "preview-member-$run@deskilo.test") || fail "W-A: preview member"
  seed_preview "${DB[wa]}" "$pv_owner" "$pv_member" || fail "W-A: preview fixture"

  start=$(seed_workspace "${DB[wa]}" a "$a_user" Europe/Paris EUR) || fail "W-A: fixture"
  start_b=$(seed_workspace "${DB[wb]}" b "$b_user" America/New_York USD) || fail "W-B: fixture"
  [ "$start" = "$start_b" ] || fail "the two windows differ: $start $start_b"
  psql "${DB[wa]}" -qX -v ON_ERROR_STOP=1 -c "insert into public.members (id, workspace_id, user_id, is_owner, is_admin)
    values ('0000000e-0a04-4000-8000-0000000e0a04', '$WS', '$a_peer', false, false)" >/dev/null \
    || fail "W-A: peer member"
  bk_a=$(seed_booking "${DB[wa]}" Europe/Paris "$bk_wa_owner" "$bk_wa_member" "$bk_wa_other") || fail "W-A: booking fixture"
  bk_b=$(seed_booking "${DB[wb]}" America/New_York "$bk_wb_owner" "$bk_wb_member" "$bk_wb_other") || fail "W-B: booking fixture"
  [ "${bk_a//[^|]/}" = "||||" ] || fail "W-A: booking windows '$bk_a'"
  [ "${bk_b//[^|]/}" = "||||" ] || fail "W-B: booking windows '$bk_b'"
  wa_inst=$(psql "${DB[wa]}" -qtAX -c "select installation_id from public.installation_identity")
  wb_inst=$(psql "${DB[wb]}" -qtAX -c "select installation_id from public.installation_identity")
  [ -n "$wa_inst" ] && [ -n "$wb_inst" ] && [ "$wa_inst" != "$wb_inst" ] \
    || fail "W-A and W-B need two installation ids: '$wa_inst' '$wb_inst'"
  seed_directory "${DB[p]}" "${API[p]}" "$wa_inst" "$wb_inst" "$d_a" "$d_b" "$d_c" || fail "P: directory fixture"
  from=$(date -u -d "$start - 1 hour" +%Y-%m-%dT%H:%M:%SZ)
  to=$(date -u -d "$start + 5 hours" +%Y-%m-%dT%H:%M:%SZ)

  cat > "$FILE" <<JSON
{
  "run": "$run",
  "password": "$PASSWORD",
  "workspaceId": "$WS",
  "windowFrom": "$from",
  "windowTo": "$to",
  "p":  {"url": "${API[p]}",  "anon": "${ANON[p]}",  "service": "${SERVICE[p]}", "db": "${DB[p]}",
         "roles": ["personal_home"],
         "user": {"id": "$p_user", "email": "topology-p-$run@deskilo.test"},
         "user2": {"id": "$p2_user", "email": "topology-p2-$run@deskilo.test"},
         "directory": {"a": {"id": "$d_a", "email": "topology-dir-a-$run@deskilo.test"},
                       "b": {"id": "$d_b", "email": "topology-dir-b-$run@deskilo.test"},
                       "c": {"id": "$d_c", "email": "topology-dir-c-$run@deskilo.test"},
                       "waRef": "$wa_inst:$WS", "wbRef": "$wb_inst:$WS", "groupId": "$GROUP"}},
  "wa": {"url": "${API[wa]}", "anon": "${ANON[wa]}", "service": "${SERVICE[wa]}", "db": "${DB[wa]}",
         "roles": ["personal_home", "workspace_host"],
         "user": {"id": "$a_user", "email": "topology-a-$run@deskilo.test"},
         "stranger": {"id": "$a_stranger", "email": "topology-a-stranger-$run@deskilo.test"},
         "peer": {"id": "$a_peer", "email": "topology-a-peer-$run@deskilo.test"},
         "reservationId": "0000000e-0a0a-4000-8000-0000000e0a0a", "timezone": "Europe/Paris",
         "booking": {"workspaceId": "$BWS", "seatId": "$BSEAT", "rentedSeatId": "$BRENTED",
                     "memberId": "$BMEMBER", "otherMemberId": "$BOTHER", "timezone": "Europe/Paris",
                     "starts": "$bk_a",
                     "owner": {"id": "$bk_wa_owner", "email": "booking-wa-owner-$run@deskilo.test"},
                     "member": {"id": "$bk_wa_member", "email": "booking-wa-member-$run@deskilo.test"},
                     "other": {"id": "$bk_wa_other", "email": "booking-wa-other-$run@deskilo.test"}},
         "preview": {"workspaceId": "$PWS", "memberId": "$PMEMBER",
                     "member": {"id": "$pv_member", "email": "preview-member-$run@deskilo.test"},
                     "owner": {"id": "$pv_owner", "email": "preview-owner-$run@deskilo.test"}}},
  "wb": {"url": "${API[wb]}", "anon": "${ANON[wb]}", "service": "${SERVICE[wb]}", "db": "${DB[wb]}",
         "roles": ["personal_home", "workspace_host"],
         "user": {"id": "$b_user", "email": "topology-b-$run@deskilo.test"},
         "booking": {"workspaceId": "$BWS", "seatId": "$BSEAT", "rentedSeatId": "$BRENTED",
                     "memberId": "$BMEMBER", "otherMemberId": "$BOTHER", "timezone": "America/New_York",
                     "starts": "$bk_b",
                     "member": {"id": "$bk_wb_member", "email": "booking-wb-member-$run@deskilo.test"}},
         "reservationId": "0000000e-0b0a-4000-8000-0000000e0b0a", "timezone": "America/New_York"}
}
JSON
  say "seeded: P ${API[p]}, W-A ${API[wa]}, W-B ${API[wb]} (descriptor $FILE)"
}

# #2561 L2 -- the gateway container, project id and API port of each role.
# P and W-B are the ids and ports prepare writes; W-A is the job's own stack.
wa_project() { sed -n 's/^project_id = "\(.*\)"$/\1/p' "$ROOT/supabase/config.toml" | head -1; }
wa_port() { awk '/^\[api\]/{a=1;next} /^\[/{a=0} a&&/^port =/{print $3; exit}' "$ROOT/supabase/config.toml"; }
role_project() {
  case "$1" in
    p) echo deskilo_topology_p ;;
    wb) echo deskilo_topology_wb ;;
    wa) wa_project ;;
  esac
}
role_port() {
  case "$1" in
    p) echo $((P_BASE + 1)) ;;
    wb) echo $((WB_BASE + 1)) ;;
    wa) wa_port ;;
  esac
}
roles_of() {
  case "$1" in
    p|wa|wb) echo "$1" ;;
    w) echo wa wb ;;
    all) echo p wa wb ;;
    *) return 1 ;;
  esac
}

dry() { [ "${TOPOLOGY_DRY_RUN:-}" = 1 ]; }
# run a docker command, or print it on a dry run
dock() { if dry; then echo "+ docker $*"; else docker "$@" >/dev/null; fi; }

# The container is the gateway of THIS job's stack for that role, or it is
# refused before anything is paused or stopped: its CLI project label names
# the project, it publishes the role's API port on the loopback, and the
# CLI did not create it to be removed when it stops.
gateway_of_this_job() { # container project port
  if dry; then echo "+ verify $1 project=$2 port=$3"; return 0; fi
  local label published auto
  label=$(docker inspect -f '{{index .Config.Labels "com.supabase.cli.project"}}' "$1" 2>/dev/null) \
    || fail "refusing $1: no such container"
  [ "$label" = "$2" ] || fail "refusing $1: it belongs to project '$label', not $2"
  published=$(docker inspect -f '{{range $p, $b := .HostConfig.PortBindings}}{{range $b}} {{.HostPort}}{{end}}{{end}}' "$1")
  case " $published " in *" $3 "*) ;; *) fail "refusing $1: it publishes$published, not $3" ;; esac
  auto=$(docker inspect -f '{{.HostConfig.AutoRemove}}' "$1")
  [ "$auto" = false ] || fail "refusing $1: a stop would remove it"
}

# Waits until the gateway answers anything at all on its port (60 s).
answers() { # port
  if dry; then echo "+ wait http://127.0.0.1:$1"; return 0; fi
  local code
  for _ in $(seq 1 60); do
    code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 2 "http://127.0.0.1:$1/rest/v1/" || true)
    [ -n "$code" ] && [ "$code" != 000 ] && return 0
    sleep 1
  done
  return 1
}

fault() { # mode target
  local mode=${1:-} target=${2:-} roles role c state
  case "$mode" in stall|block|restore) ;; *)
    echo "usage: topology_stacks.sh fault stall|block|restore p|wa|wb|w|all" >&2; exit 2 ;;
  esac
  roles=$(roles_of "$target") || {
    echo "usage: topology_stacks.sh fault stall|block|restore p|wa|wb|w|all" >&2; exit 2; }
  for role in $roles; do
    c=supabase_kong_$(role_project "$role")
    gateway_of_this_job "$c" "$(role_project "$role")" "$(role_port "$role")"
    case "$mode" in
      stall) dock pause "$c" || fail "$role: pause $c" ;;
      block) dock stop -t 2 "$c" || fail "$role: stop $c" ;;
      restore)
        if dry; then
          dock unpause "$c"; dock start "$c"
        else
          state=$(docker inspect -f '{{.State.Status}}' "$c")
          case "$state" in
            paused) docker unpause "$c" >/dev/null || fail "$role: unpause $c" ;;
            exited|created) docker start "$c" >/dev/null || fail "$role: start $c" ;;
          esac
        fi
        answers "$(role_port "$role")" || fail "$role: $c does not answer after restore" ;;
    esac
    say "$mode $role ($c)"
  done
}

facts() { # fresh|lapse wa|wb|w
  local mode=${1:-} target=${2:-} roles role out db api
  case "$mode" in fresh|lapse) ;; *)
    echo "usage: topology_stacks.sh facts fresh|lapse wa|wb|w" >&2; exit 2 ;;
  esac
  case "$target" in wa|wb) roles=$target ;; w) roles="wa wb" ;; *)
    echo "usage: topology_stacks.sh facts fresh|lapse wa|wb|w" >&2; exit 2 ;;
  esac
  if dry; then
    for role in $roles; do echo "+ facts $mode $role at P"; done
    return 0
  fi
  [ -d "$DIR/p" ] || fail "prepare has not run: $DIR"
  out=$(status "$DIR/p") || fail "P: no running stack (supabase status failed)"
  api=$(val API_URL <<<"$out"); db=$(val DB_URL <<<"$out")
  [ -n "$api" ] && [ -n "$db" ] || fail "P: supabase status reports an incomplete stack"
  local_only "$api" P
  for role in $roles; do
    psql "$db" -qX -v ON_ERROR_STOP=1 >/dev/null <<SQL || fail "P: facts $mode $role"
update public.membership_facts f
   set revision = f.revision + 1,
       asserted_at = case when '$mode' = 'fresh' then now() else now() - interval '3 hours' end,
       valid_until = case when '$mode' = 'fresh' then now() + interval '2 hours'
                          else now() - interval '2 hours' end,
       event_id = gen_random_uuid()
  from public.enrolled_installations e
 where e.origin = 'https://w-${role#w}.topology.test'
   and f.source_installation_id = e.installation_id;
SQL
    say "facts $mode $role at P"
  done
}

cleanup() {
  # #2561 L2 -- a fault a failed test left behind is lifted first: a
  # paused gateway would hold the stop, and W-A is the job's own stack.
  if command -v docker >/dev/null 2>&1; then
    for role in p wa wb; do
      c=supabase_kong_$(role_project "$role")
      case "$(docker inspect -f '{{.State.Status}}' "$c" 2>/dev/null)" in
        paused) docker unpause "$c" >/dev/null 2>&1 || true ;;
        exited) [ "$role" = wa ] && docker start "$c" >/dev/null 2>&1 || true ;;
      esac
    done
  fi
  # The shared W-A stack is disposable with the job; its fixture rows go
  # anyway so a later step of this job never meets them.
  out=$(supabase status -o env 2>/dev/null) || out=
  db=$(val DB_URL <<<"$out")
  if [ -n "$db" ]; then
    psql "$db" -qX -c "delete from public.workspaces where id in ('$WS', '$PWS', '$BWS') or name like 'SEP-06 control %'" >/dev/null 2>&1 || true
  fi
  for name in p wb; do
    [ -d "$DIR/$name" ] && supabase stop --workdir "$DIR/$name" --no-backup >/dev/null 2>&1 || true
  done
  rm -f "$FILE"
}

case "${1:-}" in
  prepare) prepare ;;
  seed) seed ;;
  down) cleanup ;;
  fault) shift; fault "$@" ;;
  facts) shift; facts "$@" ;;
  *) echo "usage: topology_stacks.sh prepare|seed|down|fault|facts" >&2; exit 2 ;;
esac
