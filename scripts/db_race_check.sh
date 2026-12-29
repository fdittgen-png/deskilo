#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# #1789 — the MCP races: the part of #1620 #1622 #1623 #1624 that needs
# two CONNECTIONS, which no pgTAP file can open (see concurrency_check.sh
# for why dblink is not an option on the local stack).
#
# Every case has the same shape:
#
#   A: begin; act as a user; <call>; signal; pg_sleep(HOLD); commit
#   B:        (after the signal) begin; act as a user; <call>; commit
#   C: a third psql counts the rows once both are done
#
# While A holds its transaction open, a third connection watches B in
# pg_stat_activity and must see it WAIT ON A LOCK. That is what proves the
# two calls overlapped: a guard that is a lock or a unique key makes the
# second session wait for the first, and a race that never waited was not
# a race. Then the counts:
#
#   1a  create_reservation_once (what MCP create_reservation binds), the
#       same request id from two sessions: one reservation, and B answers
#       A's reservation id instead of an error.
#       guard: reservation_requests primary key (0214).
#   1b  the same seat and hours under two different request ids, two
#       members: one booking and one refusal — the seat's exclusion
#       constraint.
#   2   request_invoice_void through mcp_execute_v1, one request id, two
#       sessions: one validation event, both answers name it.
#       guard: the request-id advisory lock in mcp_execute_v1 (0271).
#   3   request_subscription_change, the same: one pending event, both
#       answers name it, and the member's share is unchanged.
#   4   one person approves one event natively (A) and through MCP
#       respond_to_validation (B): one row in event_decisions, the event
#       still pending under its quorum of two.
#       guard: event_decisions_one_per_member (0017).
#
# #1631 — a command racing its own revocation. The dispatcher reads the
# consent row FOR SHARE and the revoke UPDATEs it, so whichever came
# second waits, and the database decides the order:
#
#   5   a booking committed BEFORE the revoke stays committed: A books
#       through MCP and holds, B withdraws the workspace consent natively;
#       one reservation, the consent gone, the next MCP call denied.
#   6   a call authorized AFTER a committed revoke is refused: A revokes
#       and holds, B books through MCP; `no_consent`, no reservation.
#   7   a replay is re-authorised: A revokes and holds, B replays case 5's
#       request id; refused, still one reservation. Once consent is given
#       again the replay answers the stored outcome and books nothing new.
#
# #2558 — the checked privacy writer (set_visibility_if_unchanged_network_v1):
#
#   8   PRIV-CAS. Two writes of one field from the same read: one saved,
#       the other visibility_conflict and nothing it sent applied (8a; 8d
#       with chosen spaces, whose conflict names the committed value and
#       whose re-read retry is saved); a legacy set_visibility first, the
#       same (8b); another field waits on the account lock and is saved
#       (8c). B is observed waiting on the ADVISORY lock, not a row lock.
#       guard: the per-account advisory lock every visibility writer takes.
#
# The MCP intents that need their human are asked and confirmed in the
# fixture (scripts/db_race/fixture.sql), before the race.
#
# Red-first: `--drop-guards` removes the 1a and 4 guards before racing,
# and turns the account visibility lock into a no-op, and the run must then
# FAIL on the counts of 1a and 4 and on every case 8. It is how the proof was
# made on this PR, and how it can be repeated; it breaks the database it
# runs on, so it is for a disposable stack only and the job never uses it.
#
# The business and its people stay, named by run: every id carries this
# process's pid, so a second run builds a second fixture beside the first.
# What names the installation is taken away at the end, however the run ends:
# the next script on the same database may give the installation a new id.
set -uo pipefail

DROP_GUARDS=0
if [ "${1:-}" = "--drop-guards" ]; then DROP_GUARDS=1; shift; fi
DB_URL=${1:?usage: db_race_check.sh [--drop-guards] <db url>}
HERE=$(cd "$(dirname "$0")" && pwd)
RUN="$$"
HOLD=4 # seconds A keeps its transaction open after its call
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
FAILED=0
export PGCONNECT_TIMEOUT=10
# Hard bounds: the server cancels a stuck statement, and `timeout` (where
# it exists) kills a stuck client.
LIMIT=()
command -v timeout >/dev/null 2>&1 && LIMIT=(timeout 60)

say() { printf '  %s\n' "$*"; }
bad() { echo "::error::db race: $*"; FAILED=$((FAILED + 1)); }
die() { echo "::error::db race: $*"; exit 1; }
RACE_URL=$DB_URL RACE_PGOPTIONS='-c statement_timeout=20s' RACE_LIMIT=(${LIMIT[@]+"${LIMIT[@]}"})
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
# Decimal digits are hex digits: the pid makes a valid, per-run uuid.
uid() { printf '00000000-0000-4000-8000-%08d%04d' "$RUN" "$1"; }

O=$(uid 1) B=$(uid 2) C=$(uid 3) D=$(uid 4) R=$(uid 5)
RQ1=$(uid 11) RQ2=$(uid 12) RQ3=$(uid 13) RQ4=$(uid 14) RQ1B_A=$(uid 15) RQ1B_B=$(uid 16)
RQ5=$(uid 17) RQ6=$(uid 18)

# Takes away every row of this run that names the installation: the sign-ins of
# its people, what hangs on them, and the assistant policy of its business.
take_away() {
  local people="('$O', '$B', '$C', '$D', '$R')"
  q "delete from public.mcp_action_confirmations where local_user_id in $people;
     delete from public.mcp_connections where local_user_id in $people;
     delete from public.mcp_eligibility_grants where local_user_id in $people;
     delete from public.workspace_mcp_policies where workspace_id in
       (select id from public.workspaces where created_by = '$O');
     delete from public.identity_bindings where local_user_id in $people;"
}
finish() {
  local rc=$?
  trap - EXIT
  take_away >/dev/null || { echo "::error::db race: the sign-ins of this run could not be taken away"; rc=1; }
  rm -rf "$TMP"
  exit "$rc"
}
trap finish EXIT

echo "two sessions, one MCP intent (run $RUN)"

fixture=$(PGOPTIONS='-c statement_timeout=60s' ${LIMIT[@]+"${LIMIT[@]}"} \
  psql "$DB_URL" -qtAX -v ON_ERROR_STOP=1 \
  -v run="$RUN" -v o="$O" -v b="$B" -v c="$C" -v d="$D" -v r="$R" \
  -v rq2="$RQ2" -v rq3="$RQ3" -v rq4="$RQ4" \
  -f "$HERE/db_race/fixture.sql" 2>&1) || die "the fixture would not build. psql said: $fixture"
val() { printf '%s\n' "$fixture" | sed -n "s/^$1=//p" | head -1; }
I=$(val I) WS=$(val WS) SEAT=$(val SEAT) INV=$(val INV) EV=$(val EV)
M_B=$(val M_B) M_D=$(val M_D) M_R=$(val M_R)
AM_S=$(val AM_S) AM_E=$(val AM_E) PM_S=$(val PM_S) PM_E=$(val PM_E)
MCP_S=$(val MCP_S) MCP_E=$(val MCP_E) BLK_S=$(val BLK_S) BLK_E=$(val BLK_E)
for v in I WS SEAT INV EV M_B M_D M_R AM_S AM_E PM_S PM_E MCP_S MCP_E BLK_S BLK_E; do
  [ -n "${!v}" ] || die "the fixture did not report $v. psql said: $fixture"
done
say "fixture: workspace $WS, seat $SEAT, invoice $INV, event $EV"

if [ "$DROP_GUARDS" = 1 ]; then
  q "alter table public.reservation_requests drop constraint reservation_requests_pkey;
     drop index public.event_decisions_one_per_member;
     create or replace function public.account_visibility_lock(p_user uuid)
     returns void language plpgsql volatile security definer set search_path = public
     as \$fn\$ begin null; end; \$fn\$;" >/dev/null \
    || die "could not drop the guards"
  echo "::warning::db race: RED-FIRST RUN — reservation_requests_pkey, event_decisions_one_per_member and the account visibility lock dropped; cases 1a, 4 and 8 must fail"
fi

# The claims a session acts under, inside its transaction.
claims() { # claims <user> [client]
  local client=""
  [ -n "${2:-}" ] && client=",\"client_id\":\"$2\""
  printf "set local role authenticated;\nselect set_config('request.jwt.claims', '{\"sub\":\"%s\",\"role\":\"authenticated\",\"aal\":\"aal2\",\"amr\":[{\"method\":\"oauth\"}]%s}', true) is null;\n" \
    "$1" "$client"
}

# race <case> <sql for A> <sql for B> — sets A_RC, B_RC, WAITED and
# WAIT_EVENT (what B waited on: advisory, transactionid, tuple, ...);
# the sessions' output lands in $TMP/<case>.a and $TMP/<case>.b.
race() {
  local name=$1 sig="$TMP/$1.sig" app="race-b-$RUN-$1" holder rival i
  PGOPTIONS='-c statement_timeout=30s' ${LIMIT[@]+"${LIMIT[@]}"} \
    psql "$DB_URL" -qtAX -v ON_ERROR_STOP=1 >"$TMP/$name.a" 2>&1 <<SQL &
begin;
$2
\! touch $sig
select pg_sleep($HOLD);
commit;
SQL
  holder=$!
  # B starts only once A has made its call and is holding it open.
  i=0
  while [ ! -e "$sig" ] && kill -0 "$holder" 2>/dev/null && [ "$i" -lt 150 ]; do
    sleep 0.1; i=$((i + 1))
  done
  if [ ! -e "$sig" ]; then
    kill "$holder" 2>/dev/null
    wait "$holder"; A_RC=$?; B_RC=-1; WAITED=0; WAIT_EVENT=
    bad "$name: session A never made its call: $(cat "$TMP/$name.a")"
    return 1
  fi
  PGAPPNAME="$app" PGOPTIONS='-c statement_timeout=30s -c lock_timeout=20s' ${LIMIT[@]+"${LIMIT[@]}"} \
    psql "$DB_URL" -qtAX -v ON_ERROR_STOP=1 >"$TMP/$name.b" 2>&1 <<SQL &
begin;
$3
commit;
SQL
  rival=$!
  # Watch B from a third connection while A is still open.
  WAITED=0; WAIT_EVENT=; i=0
  while kill -0 "$rival" 2>/dev/null && [ "$i" -lt $((HOLD * 10)) ]; do
    WAIT_EVENT=$(q "select coalesce(string_agg(distinct wait_event, ','), '') from pg_stat_activity
                where application_name = '$app' and wait_event_type = 'Lock'")
    if [ -n "$WAIT_EVENT" ]; then
      WAITED=1; break
    fi
    sleep 0.1; i=$((i + 1))
  done
  wait "$rival"; B_RC=$?
  wait "$holder"; A_RC=$?
  [ "$A_RC" = 0 ] || bad "$name: session A failed: $(cat "$TMP/$name.a")"
}
expect() { # expect <got> <want> <said when equal> <error otherwise>
  if [ "$1" = "$2" ]; then say "$3"; else bad "$4"; fi
}
answer() { sed -n 's/^ANSWER=//p' "$TMP/$1.$2" | head -1; }
waited() {
  if [ "$WAITED" = 1 ]; then say "$1: B waited on a lock while A held its transaction open"
  else bad "$1: B never waited on a lock while A was open — the two calls were not serialized. B said: $(cat "$TMP/$1.b")"; fi
}
live() { # live <where> — reservations of this run's workspace, still holding their seat
  q "select count(*) from public.reservations where workspace_id = '$WS' and seat_id = '$SEAT'
       and status in ('reserved', 'checked_in') and $1"
}
mcp() { # mcp <operation> <arguments json> <request id>
  printf "select 'ANSWER=' || coalesce(v->>'status', '?') || '|' || coalesce(v->'data'->>'event_id', '') || '|' || v::text
  from (select public.mcp_execute_v1('%s', '%s', '%s', '%s'::jsonb, '%s') v) s;" "$I" "$WS" "$1" "$2" "$3"
}

# ── 1a: identical booking intents ──────────────────────────────────────
echo "1a. the same booking intent from two sessions"
BOOK="$(claims "$D")
select 'ANSWER=' || public.create_reservation_once('$RQ1', '$WS', '$SEAT', null, null, null, '$AM_S', '$AM_E', false);"
race 1a "$BOOK" "$BOOK"
a=$(answer 1a a) b=$(answer 1a b)
waited 1a
if [ -n "$a" ] && [ "$a" = "$b" ]; then say "1a: both sessions answer reservation $a"
else bad "1a: A answered '${a:-nothing}', B answered '${b:-an error}' — an identical intent must answer the first booking. B said: $(cat "$TMP/1a.b")"; fi
n=$(live "starts_at = '$AM_S'")
expect "$n" 1 "1a: one reservation" "1a: $n reservations for one intent"
n=$(q "select count(*) from public.reservation_requests where workspace_id = '$WS' and client_request_id = '$RQ1'")
expect "$n" 1 "1a: one claim for the request id" "1a: $n claims for one request id"

# ── 1b: two intents, one seat ──────────────────────────────────────────
echo "1b. two different intents for the same seat and hours"
race 1b "$(claims "$R")
select 'ANSWER=' || public.create_reservation_once('$RQ1B_A', '$WS', '$SEAT', null, null, null, '$PM_S', '$PM_E', false);" \
  "$(claims "$C")
select 'ANSWER=' || public.create_reservation_once('$RQ1B_B', '$WS', '$SEAT', null, null, null, '$PM_S', '$PM_E', false);"
waited 1b
[ -n "$(answer 1b a)" ] || bad "1b: the first intent did not book: $(cat "$TMP/1b.a")"
if [ "$B_RC" != 0 ] && [ -z "$(answer 1b b)" ]; then say "1b: the rival is refused: $(grep -m1 ERROR "$TMP/1b.b")"
else bad "1b: the rival was not refused. It said: $(cat "$TMP/1b.b")"; fi
n=$(live "starts_at = '$PM_S'")
expect "$n" 1 "1b: one booking" "1b: $n bookings of one seat for the same hours"

# ── 2: identical void requests ─────────────────────────────────────────
echo "2. the same invoice void from two sessions"
VOID="$(claims "$O" claude-test)
$(mcp request_invoice_void "{\"invoice_id\":\"$INV\",\"reason\":\"duplicate\"}" "$RQ2")"
race 2 "$VOID" "$VOID"
waited 2
a=$(answer 2 a) b=$(answer 2 b)
if [ "${a%%|*}" = pending_validation ] && [ -n "$(cut -d'|' -f2 <<<"$a")" ] \
   && [ "$(cut -d'|' -f1-2 <<<"$a")" = "$(cut -d'|' -f1-2 <<<"$b")" ]; then
  say "2: both sessions answer event $(cut -d'|' -f2 <<<"$a")"
else bad "2: A answered '${a:-nothing}', B answered '${b:-nothing}' — both must name the one pending event. B said: $(cat "$TMP/2.b")"; fi
n=$(q "select count(*) from public.events where workspace_id = '$WS' and type = 'invoice_void' and payload->>'invoice_id' = '$INV'")
expect "$n" 1 "2: one validation event" "2: $n void events for one request"
n=$(q "select count(*) from public.invoices where id = '$INV' and voided_at is null")
[ "$n" = 1 ] || bad "2: the invoice was voided while its quorum of two was still open"

# ── 3: identical subscription changes ──────────────────────────────────
echo "3. the same subscription change from two sessions"
SUB="$(claims "$O" claude-test)
$(mcp request_subscription_change "{\"member_id\":\"$M_R\",\"pct\":60}" "$RQ3")"
race 3 "$SUB" "$SUB"
waited 3
a=$(answer 3 a) b=$(answer 3 b)
if [ "${a%%|*}" = pending_validation ] && [ -n "$(cut -d'|' -f2 <<<"$a")" ] \
   && [ "$(cut -d'|' -f1-2 <<<"$a")" = "$(cut -d'|' -f1-2 <<<"$b")" ]; then
  say "3: both sessions answer event $(cut -d'|' -f2 <<<"$a")"
else bad "3: A answered '${a:-nothing}', B answered '${b:-nothing}' — both must name the one pending event. B said: $(cat "$TMP/3.b")"; fi
n=$(q "select count(*) from public.events where workspace_id = '$WS' and type = 'subscription_change' and subject_member_id = '$M_R'")
expect "$n" 1 "3: one pending event" "3: $n subscription events for one request"
n=$(q "select subscription_pct from public.members where id = '$M_R'")
expect "$n" 100 "3: no effect while it waits" "3: the share is $n while its change is still pending"

# ── 4: one person, two channels, one decision ──────────────────────────
echo "4. a native approval racing the MCP one, by the same person"
race 4 "$(claims "$B")
select public.respond_to_event('$EV', true);
select 'ANSWER=native';" \
  "$(claims "$B" claude-test)
$(mcp respond_to_validation "{\"event_id\":\"$EV\",\"accept\":true}" "$RQ4")"
waited 4
say "4: the MCP answer: $(answer 4 b | cut -d'|' -f1)"
n=$(q "select count(*) from public.event_decisions where event_id = '$EV' and member_id = '$M_B'")
expect "$n" 1 "4: the person counts once" "4: $n decisions by one person on one event"
n=$(q "select status from public.events where id = '$EV'")
expect "$n" pending "4: the event still waits for its second person" "4: the event is '$n' after one person's approval under a quorum of two"
n=$(q "select subscription_pct from public.members where id = '$M_D'")
[ "$n" = 100 ] || bad "4: the change applied (share $n) on one person's approval"

# ── #1631: a command racing its own revocation ─────────────────────────
# status|code|reservation_id of one MCP call, for the cases below.
mcpr() { # mcpr <operation> <arguments json> <request id or empty>
  local rq="null"
  [ -n "${3:-}" ] && rq="'$3'"
  printf "select 'ANSWER=' || coalesce(v->>'status', '?') || '|' || coalesce(v->'error'->>'code', '') || '|' || coalesce(v->'data'->>'reservation_id', '')
  from (select public.mcp_execute_v1('%s', '%s', '%s', '%s'::jsonb, %s) v) s;" "$I" "$WS" "$1" "$2" "$rq"
}
REVOKE_D="$(claims "$D")
select 'ANSWER=' || (public.revoke_mcp_workspace_scope('claude-test', '$WS')->>'status');"
BOOK_D="$(claims "$D" claude-test)
$(mcpr create_reservation "{\"seat_id\":\"$SEAT\",\"starts_at\":\"$MCP_S\",\"ends_at\":\"$MCP_E\"}" "$RQ5")"
# Consent given again, as finalising a new connection does (0276): the
# same scope row, revoked_at cleared.
reconsent_d() {
  q "update public.mcp_connection_scopes s set revoked_at = null, consented_at = now()
       from public.mcp_connections c
      where s.connection_id = c.id and c.local_user_id = '$D' and c.client_id = 'claude-test'
        and s.workspace_id = '$WS'" >/dev/null || die "could not give d's consent again"
}
# One MCP call by d in its own session, outside any race.
d_calls() { # d_calls <operation> <arguments json> <request id or empty>
  PGOPTIONS='-c statement_timeout=20s' ${LIMIT[@]+"${LIMIT[@]}"} \
    psql "$DB_URL" -qtAX -v ON_ERROR_STOP=1 <<SQL 2>&1 | sed -n 's/^ANSWER=//p' | head -1
begin;
$(claims "$D" claude-test)
$(mcpr "$1" "$2" "${3:-}")
commit;
SQL
}

echo "5. a booking committed before the revoke stays committed"
race 5 "$BOOK_D" "$REVOKE_D"
waited 5
a=$(answer 5 a)
expect "${a%%|*}" completed "5: the booking completed" "5: the booking answered '${a:-nothing}'. A said: $(cat "$TMP/5.a")"
expect "$(answer 5 b)" revoked "5: the consent was withdrawn after it" "5: the revoke answered '$(answer 5 b)'. B said: $(cat "$TMP/5.b")"
n=$(live "starts_at = '$MCP_S'")
expect "$n" 1 "5: one reservation, kept" "5: $n reservations after a committed booking and a later revoke"
r=$(d_calls list_my_reservations '{}')
expect "$(cut -d'|' -f1-2 <<<"$r")" "denied|no_consent" "5: the next MCP call is refused: no consent" "5: after the revoke d's assistant got '$r'"

echo "6. a call authorized after a committed revoke is refused"
reconsent_d
race 6 "$REVOKE_D" "$(claims "$D" claude-test)
$(mcpr create_reservation "{\"seat_id\":\"$SEAT\",\"starts_at\":\"$BLK_S\",\"ends_at\":\"$BLK_E\"}" "$RQ6")"
waited 6
expect "$(answer 6 a)" revoked "6: the revoke committed first" "6: the revoke answered '$(answer 6 a)'. A said: $(cat "$TMP/6.a")"
b=$(answer 6 b)
expect "$(cut -d'|' -f1-2 <<<"$b")" "denied|no_consent" "6: the booking that waited is refused" "6: the booking after the revoke answered '${b:-nothing}'. B said: $(cat "$TMP/6.b")"
n=$(live "starts_at = '$BLK_S'")
expect "$n" 0 "6: no reservation" "6: $n reservations booked under revoked consent"

echo "7. a replay is re-authorised against the revoke"
reconsent_d
race 7 "$REVOKE_D" "$BOOK_D"
waited 7
b=$(answer 7 b)
expect "$(cut -d'|' -f1-2 <<<"$b")" "denied|no_consent" "7: the replay that waited is refused" "7: the replay after the revoke answered '${b:-nothing}'. B said: $(cat "$TMP/7.b")"
n=$(live "starts_at = '$MCP_S'")
expect "$n" 1 "7: still one reservation" "7: $n reservations after a refused replay"
reconsent_d
r=$(d_calls create_reservation "{\"seat_id\":\"$SEAT\",\"starts_at\":\"$MCP_S\",\"ends_at\":\"$MCP_E\"}" "$RQ5")
expect "$(cut -d'|' -f1 <<<"$r")" completed "7: with consent back, the replay answers the stored outcome" "7: the replay under renewed consent answered '$r'"
expect "$(cut -d'|' -f3 <<<"$r")" "$(cut -d'|' -f3 <<<"$a")" "7: the same reservation id as case 5" "7: the replay named reservation '$(cut -d'|' -f3 <<<"$r")', case 5 booked '$(cut -d'|' -f3 <<<"$a")'"
n=$(live "starts_at = '$MCP_S'")
expect "$n" 1 "7: and books nothing new" "7: $n reservations after the replay"

# ── #2558 PRIV-CAS: two checked privacy writes that read the same value ─
# A and B both read c's field and send it as `expected`. A holds its
# transaction open; B must wait on the ACCOUNT lock (an advisory lock: a
# row lock would mean B had already compared against a stale read), then
# see A's committed value and answer visibility_conflict (PT409) without
# writing anything it sent. 8b: a legacy set_visibility first, the same.
# 8c: another field waits but both are saved. 8d: chosen spaces; the
# conflict names A's committed value, B's spaces are not saved, and B's
# retry from that value is.
vis() { # vis <field> <audience> <expected audience> [refs sql] [expected refs json]
  # A notice ANSWER=ok|<sqlstate>|<detail>.
  printf "do \$v\$ declare v_detail text; begin
  perform public.set_visibility_if_unchanged_network_v1('%s', '%s', %s,
    jsonb_build_object('audience', '%s', 'workspace_refs', '%s'::jsonb));
  raise notice 'ANSWER=ok|';
exception when others then
  get stacked diagnostics v_detail = pg_exception_detail;
  raise notice 'ANSWER=%%|%%', sqlstate, v_detail;
end \$v\$;" "$1" "$2" "${4:-null}" "$3" "${5:-[]}"
}
vans() { sed -n 's/.*ANSWER=//p' "$TMP/$1.$2" | head -1 | cut -d'|' -f1; }
vdetail() { sed -n 's/.*ANSWER=//p' "$TMP/$1.$2" | head -1 | cut -d'|' -f2-; }
vsaved() { q "select public.account_audience_of('$C', '$1')"; }
vrefs() { q "select count(*) from public.account_field_audience_spaces where user_id = '$C' and field = '$1'"; }
advisory() { # advisory <case> — B waited on the account's advisory lock
  if [ "$WAITED" = 1 ] && [ "$WAIT_EVENT" = advisory ]; then
    say "PRIV-CAS $1: B waited on the account's advisory lock while A held its transaction open"
  else bad "PRIV-CAS $1: B did not wait on the advisory lock (waited=$WAITED on '${WAIT_EVENT:-nothing}') — the checked writes were not serialized by the account lock. B said: $(cat "$TMP/$1.b")"; fi
}
WS_REF=$(q "select network_id from public.workspaces where id = '$WS'")
[ -n "$WS_REF" ] || die "the race workspace has no network reference"

echo "8. PRIV-CAS: two checked privacy writes from the same read"
race 8a "$(claims "$C")
$(vis presence my_spaces nobody)" "$(claims "$C")
$(vis presence nobody nobody)"
advisory 8a
expect "$(vans 8a a)|$(vans 8a b)" "ok|PT409" "PRIV-CAS 8a: the first wins, the second is visibility_conflict" \
  "PRIV-CAS 8a: A answered '$(vans 8a a)', B answered '$(vans 8a b)'. B said: $(cat "$TMP/8a.b")"
expect "$(vsaved presence)" my_spaces "PRIV-CAS 8a: the conflict wrote nothing" "PRIV-CAS 8a: presence is '$(vsaved presence)'"

race 8b "$(claims "$C")
select public.set_visibility('about', 'my_spaces', null);" "$(claims "$C")
$(vis about signed_in nobody)"
advisory 8b
expect "$(vans 8b b)" PT409 "PRIV-CAS 8b: after a legacy write the checked one conflicts" \
  "PRIV-CAS 8b: B answered '$(vans 8b b)'. B said: $(cat "$TMP/8b.b")"
expect "$(vsaved about)" my_spaces "PRIV-CAS 8b: the legacy value stays" "PRIV-CAS 8b: about is '$(vsaved about)'"

race 8c "$(claims "$C")
$(vis identity nobody my_spaces)" "$(claims "$C")
$(vis reachability nobody my_spaces)"
advisory 8c
expect "$(vans 8c a)|$(vans 8c b)" "ok|ok" "PRIV-CAS 8c: another field is no conflict" \
  "PRIV-CAS 8c: A answered '$(vans 8c a)', B answered '$(vans 8c b)'. B said: $(cat "$TMP/8c.b")"
expect "$(vsaved identity)|$(vsaved reachability)" "nobody|nobody" "PRIV-CAS 8c: both fields are saved" \
  "PRIV-CAS 8c: identity is '$(vsaved identity)', reachability '$(vsaved reachability)'"

race 8d "$(claims "$C")
$(vis contact_channels my_spaces nobody)" "$(claims "$C")
$(vis contact_channels chosen_spaces nobody "array['$WS_REF']")"
advisory 8d
expect "$(vans 8d a)|$(vans 8d b)" "ok|PT409" "PRIV-CAS 8d: chosen spaces from a stale read are visibility_conflict" \
  "PRIV-CAS 8d: A answered '$(vans 8d a)', B answered '$(vans 8d b)'. B said: $(cat "$TMP/8d.b")"
expect "$(vdetail 8d b)" '{"audience": "my_spaces", "workspace_refs": []}' \
  "PRIV-CAS 8d: the conflict names the committed value" "PRIV-CAS 8d: the conflict detail is '$(vdetail 8d b)'"
expect "$(vsaved contact_channels)|$(vrefs contact_channels)" "my_spaces|0" \
  "PRIV-CAS 8d: neither B's audience nor its spaces were saved" \
  "PRIV-CAS 8d: contact_channels is '$(vsaved contact_channels)' with $(vrefs contact_channels) chosen spaces"
r=$(PGOPTIONS='-c statement_timeout=20s' ${LIMIT[@]+"${LIMIT[@]}"} psql "$DB_URL" -qtAX -v ON_ERROR_STOP=1 2>&1 <<SQL
begin;
$(claims "$C")
$(vis contact_channels chosen_spaces my_spaces "array['$WS_REF']")
commit;
SQL
)
expect "$(sed -n 's/.*ANSWER=//p' <<<"$r" | head -1 | cut -d'|' -f1)|$(vsaved contact_channels)|$(vrefs contact_channels)" \
  "ok|chosen_spaces|1" "PRIV-CAS 8d: the retry from the re-read value is saved" \
  "PRIV-CAS 8d: the retry said '$r'; contact_channels is '$(vsaved contact_channels)' with $(vrefs contact_channels) spaces"

if [ "$FAILED" -gt 0 ]; then
  echo "db race: $FAILED assertion(s) failed"
  exit 1
fi
echo "two sessions, one MCP intent: every race has one winner"
