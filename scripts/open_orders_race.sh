#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Two orders of one connection arrive at the same moment, and the supplier has set how many may wait for an answer (1533).
# (A) One place is left: the first order takes it and keeps its transaction open, the second WAITS and hears that enough are
# open; one order is there. (B) Two places are left: the second WAITS and comes in too. A first order that never took the
# connection, or a second that never waited, fails the script. Fresh ids per run; the cleanup removes the business and puts the
# list of the servers back.
set -euo pipefail
url=${1:?usage: open_orders_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
owner=$(uid) customer=$(uid) link=$(uid) installation=$(uid) line=$(uid)
other='https://b.example.org'
scratch=$(mktemp -d)
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
servers=$(q "select public.setting_value(null, 'instance.linked_servers')")
cleanup() {
  local original_status=$?
  psql "$url" -X -q -v ON_ERROR_STOP=1 >/dev/null <<SQL || { echo "::error::the open orders race left something behind" >&2; original_status=1; }
begin;
select public.store_setting(null, 'instance.linked_servers', '$servers'::jsonb, 'race', null);
alter table public.members disable trigger members_protect_last_owner;
delete from public.workspaces where created_by = '$owner';
alter table public.members enable trigger members_protect_last_owner;
delete from auth.users where id = '$owner';
commit;
SQL
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
psql "$url" -X -q -v ON_ERROR_STOP=1 >/dev/null <<SQL
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('$owner', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$owner@open-orders.test', '', now(), now(), now());
select set_config('request.jwt.claims', '{"sub":"$owner","role":"authenticated","aal":"aal2"}', false);
select public.create_workspace_once(gen_random_uuid(), 'Open orders $owner', 'FR', 'EUR', 'Europe/Paris', 'dev', false, '{}');
select set_config('request.jwt.claims', '', false);
update public.workspaces set vat_regime_confirmed_at = now(),
  feature_flags = feature_flags || (select jsonb_object_agg(feature_key, true) from public.feature_registry_entries where countries is null)
 where created_by = '$owner';
insert into public.members (id, workspace_id, status) select '$customer', id, 'customer' from public.workspaces where created_by = '$owner';
insert into public.billing_parties (member_id, workspace_id, first_name, last_name, country_code)
select '$customer', id, 'Sophie', 'Martin', 'FR' from public.workspaces where created_by = '$owner';
insert into public.remote_business_links (link_id, workspace_id, inviting, side, member_id, state, peer_origin, peer_installation_id,
  peer_trade_business_id, peer_name, peer_environment, keys_since, active_at, agreed_at, out_key_id, out_secret_id, in_key_id, in_secret_id)
select '$link', w.id, true, 'seller', '$customer', 'active', '$other', '$installation', gen_random_uuid(), 'Other GmbH',
  public.business_environment(w.id), now(), now(), now(), 'link:$link:1:inviting-to-accepting', public.remote_link_secret_put(repeat('a', 64)),
  'link:$link:1:accepting-to-inviting', public.remote_link_secret_put(repeat('b', 64))
  from public.workspaces w where w.created_by = '$owner';
select public.store_setting(null, 'instance.linked_servers', to_jsonb('$other'::text), 'race', null);
SQL
cat >"$scratch/order.sql" <<SQL
-- the other server's order p_ref of one line, signed with the key of the connection, and the word it hears
create function pg_temp.comes(p_ref uuid) returns text language plpgsql as \$f\$
declare
  v_terms jsonb := '{"reference": "R-1", "currency": "EUR", "lines": [{"id": "$line", "description": "Cloths", "quantity": "2", "unit_price_cents": 1500}]}';
  v_event uuid := gen_random_uuid();
  v_body text := jsonb_build_object('method', 'hmac-sha256-v1', 'kind', 'order.place', 'link_id', '$link', 'generation', 1, 'sequence', 1, 'order_ref', p_ref,
    'terms', v_terms, 'fingerprint', public.remote_order_fingerprint(v_terms))::text;
  v_time bigint := floor(extract(epoch from now()));
  v_digest text := encode(sha256(convert_to(v_body, 'UTF8')), 'hex');
  v_key text := 'link:$link:1:accepting-to-inviting';
  v jsonb;
begin
  v := public.business_inbox_accept('POST', '/business-inbox', jsonb_build_object('x-deskilo-protocol', '1', 'x-deskilo-purpose', 'business_link',
    'x-deskilo-source', '$installation', 'x-deskilo-target', public.installation_id(), 'x-deskilo-event', v_event, 'x-deskilo-timestamp', v_time::text,
    'x-deskilo-digest', v_digest, 'x-deskilo-key', v_key, 'x-deskilo-signature', encode(extensions.hmac(convert_to(public.federation_signing_input('POST',
      '/business-inbox', 'business_link', '$installation', public.installation_id(), v_event, v_time, v_digest, v_key), 'UTF8'), convert_to(repeat('b', 64), 'UTF8'), 'sha256'), 'hex')),
    encode(convert_to(v_body, 'UTF8'), 'base64'));
  return 'heard ' || concat_ws(' ', v ->> 'outcome', v #>> '{answer,reason}');
end \$f\$;
SQL
# room N: N orders more may wait than wait now
room() {
  q "select public.store_setting(w.id, 'sales.open_orders_per_connection', to_jsonb($1 + (select count(*) from public.remote_orders o where o.link_id = '$link' and o.state = 'open')), 'race', null)
       from public.workspaces w where w.created_by = '$owner'" >/dev/null
}
waiting() { q "select count(*) || ' ' || count(sales_order_id) from public.remote_orders where link_id = '$link' and state = 'open'"; }
wait_marker() {
  local i=0
  while (( i < 100 )); do [[ -e "$1" ]] && return 0; sleep 0.1; ((i+=1)); done
  echo "::error::the first order did not come in" >&2; return 1
}
wait_lock() {
  local i=0
  while (( i < 100 )); do
    [[ $(q "select count(*) from pg_stat_activity where application_name = '$1' and wait_event_type = 'Lock'") != 0 ]] && return 0
    sleep 0.1; ((i+=1))
  done
  echo "::error::the second order did not wait for the first: $1" >&2; return 1
}

# race NAME WORDS: the first order's transaction stays open until the second order waits for it; the second hears WORDS
race() {
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/first_$1" 2>&1 <<SQL &
begin;
\\i $scratch/order.sql
select pg_temp.comes('$(uid)');
\\! touch '$scratch/ready_$1'
select pg_sleep(5);
commit;
SQL
  local first=$!
  wait_marker "$scratch/ready_$1"
  PGAPPNAME="open-orders-$1" psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/second_$1" 2>&1 <<SQL &
\\i $scratch/order.sql
select pg_temp.comes('$(uid)');
SQL
  local second=$!
  wait_lock "open-orders-$1"
  wait "$first"
  wait "$second" || true
  grep -qx 'heard applied' "$scratch/first_$1" || { echo "::error::the first order was not taken" >&2; cat "$scratch/first_$1" >&2; exit 1; }
  grep -qx "heard $2" "$scratch/second_$1" || { echo "::error::the second order did not hear: $2" >&2; cat "$scratch/second_$1" >&2; exit 1; }
}

# (A) one place for two
room 1
race a 'order_refused too_many_open'
expect "the last place is taken once, and one draft is made" "$(waiting)" "1 1"

# (B) two places for two
room 2
race b 'applied'
expect "both came in, each with its draft" "$(waiting)" "3 3"
echo "open orders race: ok"
