#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Two businesses on two servers connect, each in a database of its own, and this script is the way between them: it takes what
# one side has to send, hands headers and body to the other as the server function does, and gives the answer back. It loses an
# answer, hands a message over twice, also from two sessions at once, changes one, signs one with another key, moves one of the
# two to another address with new keys, and ends the link. Then they connect again and exchange orders with the same accidents.
# After each step both sides say the same, and no message counts twice.
# One pgTAP file sees one database, so there the other side is only imitated; here both are the real one.
#
# Fresh ids per run; the two databases are copies nobody else uses meanwhile, and what is changed is put back at the end.
set -euo pipefail
usage='usage: business_exchange_check.sh DATABASE_URL OTHER_DATABASE_URL'
a=${1:?$usage}
b=${2:?$usage}
[[ "$a" != "$b" ]] || { echo "::error::two businesses on two servers need two databases" >&2; exit 1; }
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
uid() { uuidgen | tr 'A-Z' 'a-z'; }
owner=$(uid)
scratch=$(mktemp -d)

# sql DATABASE TEXT [NAME=VALUE]...: what the text answers; :'NAME' in it is the value.
sql() {
  local db=$1 text=$2 values=() v
  shift 2
  for v in "$@"; do values+=(-v "$v"); done
  psql "$db" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose ${values[@]+"${values[@]}"} <<<"$text"
}
# person DATABASE TEXT [NAME=VALUE]...: the same as the owner of the business there, signed in with the second factor.
person() {
  local db=$1 text=$2
  shift 2
  sql "$db" "begin;
set local \"request.jwt.claims\" = '{\"sub\":\"$owner\",\"role\":\"authenticated\",\"aal\":\"aal2\"}';
set local role authenticated;
$text
commit;" "$@"
}
# refused LABEL CODE COMMAND...: the command has to fail with that code.
refused() {
  local label=$1 code=$2 said
  shift 2
  if said=$("$@" 2>&1); then echo "::error::$label: expected $code, got '$said'" >&2; exit 1; fi
  [[ "$said" == *"$code:"* ]] || { echo "::error::$label: expected $code, got '$said'" >&2; exit 1; }
}

config_a=$(sql "$a" "select coalesce(jsonb_agg(c), '[]') from public.push_config c;")
config_b=$(sql "$b" "select coalesce(jsonb_agg(c), '[]') from public.push_config c;")
installation_b=$(sql "$b" "select public.installation_id();")
limit_b=$(sql "$b" "select coalesce(public.setting_value(null, 'instance.max_businesses'), 'null');")
# put_back DATABASE CONFIG: takes away what this run made there.
put_back() {
  person "$1" "select public.instance_linked_servers_set_v1('{}');" >/dev/null &&
    sql "$1" "alter table public.members disable trigger members_protect_last_owner;
delete from public.workspaces where created_by = :'owner';
alter table public.members enable trigger members_protect_last_owner;
delete from public.platform_admins where user_id = :'owner';
delete from public.push_config;
insert into public.push_config select * from jsonb_populate_recordset(null::public.push_config, :'config');" \
      "owner=$owner" "config=$2" >/dev/null
}
cleanup() {
  local original_status=$?
  { put_back "$a" "$config_a" && put_back "$b" "$config_b" && serves "$b" "$installation_b" '' &&
    sql "$b" "select public.store_setting(null, 'instance.max_businesses', :'limit'::jsonb, 'exchange', null);" "limit=$limit_b"; } >/dev/null ||
    echo "::warning::business exchange fixture cleanup failed" >&2
  rm -rf "$scratch"
  exit "$original_status"
}

# serves DATABASE INSTALLATION ADDRESS: the database is that installation, reached at that address (empty: as it is).
serves() {
  sql "$1" "update public.installation_identity set installation_id = :'id';
update public.push_config set functions_url = :'address' || '/functions/v1' where :'address' <> '';" "id=$2" "address=$3"
}
# business DATABASE NAME SERVERS: its owner, who also runs the server, its test and its live business, and the servers it names.
business() {
  sql "$1" "insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (:'owner', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', :'owner' || '@exchange.test', '', now(), now(), now());
insert into public.platform_admins (user_id) values (:'owner');
delete from public.push_config;
insert into public.push_config (id, functions_url, anon_key) values (true, 'https://unset.example.org/functions/v1', 'anon');" "owner=$owner"
  person "$1" "select public.create_workspace_once(gen_random_uuid(), :'name', 'FR', 'EUR', 'Europe/Paris', 'dev', true, '{\"environmentPairs\": true}');" "name=$2" >/dev/null
  sql "$1" "update public.workspaces set feature_flags = feature_flags
   || (select jsonb_object_agg(feature_key, true) from public.feature_registry_entries where countries is null) where created_by = :'owner';" "owner=$owner"
}
# of DATABASE ENVIRONMENT: the business of this run there, 'test' or 'live'.
of() { sql "$1" "select id from public.workspaces where created_by = :'owner' and public.business_environment(id) = :'env';" "owner=$owner" "env=$2"; }
# customer BUSINESS: a new customer of a business on the second server; its id.
customer() {
  local id
  id=$(uid)
  sql "$b" "insert into public.members (id, workspace_id, status) values (:'id', :'ws', 'customer');
insert into public.billing_parties (member_id, workspace_id, first_name, last_name, country_code) values (:'id', :'ws', 'Sophie', 'Martin', 'FR');" "id=$id" "ws=$1"
  echo "$id"
}

# The server function, step by step.
take() { sql "$1" "set role service_role; select public.business_outbox_take(60);"; }
hand() {
  sql "$1" "set role service_role;
select public.business_inbox_accept('POST', '/business-inbox', :'m'::jsonb -> 'headers', encode(convert_to(:'m'::jsonb ->> 'body', 'UTF8'), 'base64'));" "m=$2"
}
settle() {
  sql "$1" "set role service_role;
select public.business_outbox_settle((:'m'::jsonb ->> 'event_id')::uuid, (:'m'::jsonb ->> 'lease_token')::uuid, :'r'::jsonb);" "m=$2" "r=$3"
}
# field JSON PATH: one value of it.
field() { sql "$a" "select :'j'::jsonb #>> :'p'::text[];" "j=$1" "p={$2}"; }
# carry FROM TO [lost|twice]: one message there and its answer back; says what it was, what the other side did and how it is
# booked. Lost: the answer never arrives. Twice: the message is handed over again before the answer is.
carry() {
  local message reply again='' booked
  message=$(take "$1")
  [[ -n "$message" ]] || { echo nothing; return; }
  reply=$(hand "$2" "$message")
  [[ "${3:-}" != twice ]] || again=" $(field "$(hand "$2" "$message")" outcome)"
  booked=$(settle "$1" "$message" "$([[ "${3:-}" == lost ]] && echo '{"outcome": "no_answer"}' || echo "$reply")")
  echo "$(field "$(field "$message" body)" kind) $(field "$reply" outcome)$again $(field "$booked" state)"
}
# due DATABASE: what waits there for its next attempt goes now.
due() { sql "$1" "update public.business_outbox set next_attempt_at = now() where state = 'pending';"; }
# states: how the link stands on the first server and on the second.
states() {
  local q="select state from public.remote_business_links where link_id = :'link';"
  echo "$(sql "$a" "$q" "link=$link")/$(sql "$b" "$q" "link=$link")"
}
invite() {
  text=$(person "$a" "select public.remote_link_invite_v1(:'ws', 'buyer', :'party', gen_random_uuid()) ->> 'link_text';" "ws=$buyer" "party=$supplier")
  link=${text#*link=}; link=${link%%#*}
}
# accept BUSINESS CUSTOMER: the second server agrees to the text.
accept() {
  person "$b" "select public.remote_link_accept_v1(:'ws', :'text', 'seller', :'party', gen_random_uuid()) ->> 'state';" "ws=$1" "text=$text" "party=$2"
}
# agree: the first server agrees to what it is shown.
agree() {
  person "$a" "select public.remote_link_agree_v1(:'link', (select coalesce(x #>> '{renewal,seen}', x ->> 'seen')
     from jsonb_array_elements(public.remote_links_v1(:'ws') -> 'links') x where x ->> 'link_id' = :'link')) ->> 'state';" "link=$link" "ws=$buyer"
}
set_state() { person "$1" "select public.remote_link_set_state_v1(:'link', :'state') ->> 'state';" "link=$link" "state=$2"; }

trap cleanup EXIT
business "$a" 'Exchange buyer'
business "$b" 'Exchange seller'
serves "$a" "$(sql "$a" "select public.installation_id();")" https://a.example.org
serves "$b" "$(uid)" https://b.example.org
person "$a" "select public.instance_linked_servers_set_v1(array['https://b.example.org', 'https://c.example.org']);" >/dev/null
person "$b" "select public.instance_linked_servers_set_v1(array['https://a.example.org']);" >/dev/null
buyer=$(of "$a" test) seller=$(of "$b" test) live=$(of "$b" live) supplier=$(uid)
for v in "$buyer" "$seller" "$live"; do
  [[ "$v" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::fixture incomplete: '$buyer' '$seller' '$live'" >&2; exit 1; }
done
sql "$a" "insert into public.suppliers (id, workspace_id, supplier_number, name) values (:'id', :'ws', 'S-1', 'Exchange seller');" "id=$supplier" "ws=$buyer"
customer=$(customer "$seller")

# a live business does not connect with a test business
invite
expect "the live business asks" "$(accept "$live" "$(customer "$live")")" "waiting_them"
expect "live with test" "$(carry "$b" "$a")" "link.claim environment_differs refused"
expect "nothing is connected" "$(states)" "/ended"

# the handshake: the card, the claim whose answer is lost, the agreement that arrives twice
invite
question=$(person "$b" "select public.remote_link_open_v1(:'ws', :'text');" "ws=$seller" "text=$text")
expect "the second server sees who invites" "$(field "$(hand "$a" "$question")" answer,card,name)" "Exchange buyer"
expect "the second server agrees" "$(accept "$seller" "$customer")" "waiting_them"
expect "the answer to the claim is lost" "$(carry "$b" "$a" lost)" "link.claim applied pending"
expect "the first server knows more than the second" "$(states)" "waiting_us/waiting_them"
due "$b"
expect "the claim goes again" "$(carry "$b" "$a")" "link.claim duplicate delivered"
expect "the first server agrees" "$(agree)" "waiting_them"
expect "the agreement arrives twice" "$(carry "$a" "$b" twice)" "link.agreed applied duplicate delivered"
expect "both are connected" "$(states)" "active/active"
expect "nothing is left to send" "$(carry "$a" "$b")/$(carry "$b" "$a")" "nothing/nothing"

# the text was used: a third business gets nothing with it
refused "a third business with the used text" DKR07 accept "$live" "$(customer "$live")"

# one message from two sessions at the same moment
expect "the first server pauses" "$(set_state "$a" paused)" "paused_us"
message=$(take "$a")
hand "$b" "$message" >"$scratch/one" & one=$!
hand "$b" "$message" >"$scratch/two" & two=$!
wait "$one"; wait "$two"
outcomes=$(for f in one two; do field "$(<"$scratch/$f")" outcome; done | sort | xargs)
expect "two sessions, one of them applies it" "$outcomes" "applied duplicate"
expect "the answer is booked" "$(field "$(settle "$a" "$message" '{"outcome": "applied"}')" state)" "delivered"
expect "both know of the pause" "$(states)" "paused_us/paused_them"
expect "the first server goes on" "$(set_state "$a" active)" "active"
expect "the second is told" "$(carry "$a" "$b")" "link.resumed applied delivered"
expect "both go on" "$(states)" "active/active"

# another key, and a body somebody changed on the way
expect "the second server pauses" "$(set_state "$b" paused)" "paused_us"
message=$(take "$b")
changed=$(sql "$a" "select jsonb_set(:'m', '{body}', to_jsonb(replace(:'m'::jsonb ->> 'body', 'link.paused', 'link.ended')));" "m=$message")
expect "a changed body" "$(field "$(hand "$a" "$changed")" outcome)" "bad_digest"
forged=$(sql "$b" "select jsonb_build_object('body', :'m'::jsonb ->> 'body', 'headers', public.business_message_headers(l.out_key_id,
  repeat('0', 64), l.peer_installation_id, gen_random_uuid(), :'m'::jsonb ->> 'body')) from public.remote_business_links l where l.link_id = :'link';" "m=$message" "link=$link")
expect "another key" "$(field "$(hand "$a" "$forged")" outcome)" "unauthorized"
expect "neither changed anything" "$(states)" "active/paused_us"
settle "$b" "$message" '{"outcome": "no_answer"}' >/dev/null
due "$b"
expect "the real one arrives" "$(carry "$b" "$a")" "link.paused applied delivered"
set_state "$b" active >/dev/null
expect "and the end of that pause" "$(carry "$b" "$a")" "link.resumed applied delivered"

# the second business moves to another server while a message of the first is under way
expect "the first server pauses again" "$(set_state "$a" paused)" "paused_us"
old=$(take "$a")
expect "it arrives before the move" "$(field "$(hand "$b" "$old")" outcome)" "applied"
settle "$a" "$old" '{"outcome": "no_answer"}' >/dev/null
serves "$b" "$(uid)" https://c.example.org
due "$a"
expect "the new server does not know the old keys" "$(carry "$a" "$b")" "link.paused unauthorized pending"
text=$(person "$a" "select public.remote_link_renew_v1(:'link', gen_random_uuid()) ->> 'link_text';" "link=$link")
accept "$seller" "$customer" >/dev/null
expect "the moved business asks for new keys" "$(carry "$b" "$a")" "link.claim applied delivered"
due "$a"
message=$(take "$a")
expect "until the first server agrees nothing goes to the new address" "$(field "$message" origin)" "https://b.example.org"
agree >/dev/null
expect "an answer of the old address comes too late" "$(field "$(settle "$a" "$message" '{"outcome": "link_ended"}')" state)" "lease_lost"
expect "the agreement goes first" "$(carry "$a" "$b")" "link.agreed applied delivered"
message=$(take "$a")
expect "the message under way goes to the new address" "$(field "$message" origin)" "https://c.example.org"
expect "under its id and with its text" "$(field "$message" event_id) $(field "$message" body)" "$(field "$old" event_id) $(field "$old" body)"
expect "it had arrived before the move: it counts once" "$(field "$(hand "$b" "$message")" outcome)" "duplicate"
settle "$a" "$message" '{"outcome": "duplicate"}' >/dev/null
expect "a message with the old keys" "$(field "$(hand "$b" "$old")" outcome)" "unauthorized"
expect "the first server goes on with the new keys" "$(set_state "$a" active)" "active"
expect "the second is told with the new keys" "$(carry "$a" "$b")" "link.resumed applied delivered"
expect "both go on after the move" "$(states)" "active/active"

# the end, told by one side, arriving twice
expect "the second server ends it" "$(set_state "$b" ended)" "ended"
expect "the first is told twice" "$(carry "$b" "$a" twice)" "link.ended applied duplicate delivered"
expect "ended on both" "$(states)" "ended/ended"
refused "an ended link does not go on" DKR12 set_state "$a" active
expect "nothing is left" "$(carry "$a" "$b")/$(carry "$b" "$a")" "nothing/nothing"
echo "business exchange: two servers connect, pause, change keys and address and part, with answers lost and messages sent twice"

# ── orders ───────────────────────────────────────────────────────────────────
# order: a new draft purchase order of the first business for two pieces of what the second one sells; its id.
order() {
  local id
  id=$(uid)
  sql "$a" "insert into public.purchase_orders (id, workspace_id, year, number, supplier_id, currency, recipient_email, created_by_member_id)
select :'id', m.workspace_id, 2026, (select count(*) + 1 from public.purchase_orders p where p.workspace_id = m.workspace_id), :'supplier', 'EUR', 'seller@exchange.test', m.id from public.members m where m.workspace_id = :'ws' and m.user_id = :'owner';
insert into public.purchase_order_lines (workspace_id, order_id, line_no, service_id, description, quantity, unit, unit_price_cents, vat_rate_percent)
values (:'ws', :'id', 1, :'item', 'Cloths', 2, :'unit', 1200, 20);" "id=$id" "supplier=$supplier" "ws=$buyer" "owner=$owner" "item=$bought" "unit=$unit"
  echo "$id"
}
send() { person "$a" "select public.remote_order_send_v1(:'id', gen_random_uuid()) ->> 'state';" "id=$1"; }
withdraw() { person "$a" "select public.remote_order_withdraw_v1(:'id') ->> 'state';" "id=$1"; }
# there ORDER COLUMN: what the second server holds of it.
there() {
  local ref
  ref=$(sql "$a" "select order_ref from public.remote_orders where purchase_order_id = :'id' order by created_datetime desc limit 1;" "id=$1")
  sql "$b" "select to_jsonb(o) ->> :'column' from public.remote_orders o where o.order_ref = :'ref';" "ref=$ref" "column=$2"
}
confirm() { confirm_as "$(there "$1" sales_order_id)" "$(there "$1" fingerprint)"; }
confirm_as() { person "$b" "select public.remote_order_confirm_v1(:'sale', :'terms', gen_random_uuid()) ->> 'state';" "sale=$1" "terms=$2"; }
decline() { person "$b" "select public.remote_order_decline_v1(:'sale', 'Sold out', gen_random_uuid()) ->> 'state';" "sale=$(there "$1" sales_order_id)"; }
# stands ORDER: the exchange and the purchase order on the first server, the exchange on the second.
stands() {
  echo "$(sql "$a" "select concat_ws(' ', o.state, o.reason, p.state) from public.purchase_orders p join public.remote_orders o on o.purchase_order_id = p.id
    where p.id = :'id' order by o.created_datetime desc limit 1;" "id=$1")/$(there "$1" state)"
}
# broken FROM TO: the next message is taken and never arrives, arrives and its answer is lost, then arrives twice.
broken() {
  local message
  message=$(take "$1")
  settle "$1" "$message" '{"outcome": "no_answer"}' >/dev/null
  due "$1"
  carry "$1" "$2" lost
  due "$1"
  carry "$1" "$2" twice
}
# counted DATABASE TABLE: how many rows the business of this run has there.
counted() { sql "$1" "select count(*) from public.$2 t join public.workspaces w on w.id = t.workspace_id where w.created_by = :'owner';" "owner=$owner"; }

# a server that has all the businesses it may have still connects the ones it has
sql "$b" "select public.store_setting(null, 'instance.max_businesses', to_jsonb(public.instance_business_count()), 'exchange', null);" >/dev/null
invite
expect "a full server connects" "$(accept "$seller" "$customer")" "waiting_them"
expect "the claim of the full server" "$(carry "$b" "$a")" "link.claim applied delivered"
expect "its partner agrees" "$(agree)" "waiting_them"
expect "the full server is told" "$(carry "$a" "$b")" "link.agreed applied delivered"
expect "both are connected again" "$(states)" "active/active"
sql "$b" "select public.store_setting(null, 'instance.max_businesses', :'limit'::jsonb, 'exchange', null);" "limit=$limit_b" >/dev/null

bought=$(uid) sold=$(uid)
unit=$(sql "$b" "select code from public.workspace_units where workspace_id = :'ws' and not archived order by code limit 1;" "ws=$seller")
sql "$a" "insert into public.services (id, workspace_id, name, price_cents, stockable, purchasable) values (:'id', :'ws', 'Cloths', 9999, true, true);
insert into public.supplier_item_mappings (workspace_id, supplier_id, item_id, article_ref) values (:'ws', :'supplier', :'id', 'CLOTH');" "id=$bought" "ws=$buyer" "supplier=$supplier"
sql "$b" "update public.workspaces set feature_flags = feature_flags || '{\"goodsDelivery\": false}', street = '1 rue du Quai', city = 'Pezenas',
  postal_code = '34120', address = '1 rue du Quai', vat_regime_confirmed_at = now() where id = :'ws';
insert into public.services (id, workspace_id, name, price_cents, stockable, sellable, inventory_unit, vat_rate_id)
values (:'id', :'ws', 'Cloths', 1200, true, true, :'unit', (select r.id from public.vat_rates r where r.workspace_id = :'ws' and r.active order by r.id limit 1));
insert into public.item_codes (workspace_id, item_id, code, kind) values (:'ws', :'id', 'CLOTH', 'own');" "id=$sold" "ws=$seller" "unit=$unit"
thrice() { printf '%s applied pending\n%s duplicate duplicate delivered' "$1" "$1"; }

# an order and its confirmation, each lost once on the way, its answer lost once, and sent twice
one=$(order)
expect "the first server sends an order" "$(send "$one")" "sending"
expect "the order goes until it is answered" "$(broken "$a" "$b")" "$(thrice order.place)"
expect "one draft waits" "$(stands "$one")/$(counted "$b" customer_orders)" "received sent/open/1"
expect "the second server confirms" "$(confirm "$one")" "confirmed"
refused "a confirmed order is not declined" DKR22 decline "$one"
expect "the confirmation goes until it is answered" "$(broken "$b" "$a")" "$(thrice order.confirmed)"
expect "one confirmation on both" "$(stands "$one")" "confirmed sent/confirmed"

# the same with an order that is declined, which can then go again
two=$(order)
send "$two" >/dev/null
expect "a second order" "$(carry "$a" "$b")" "order.place applied delivered"
expect "the second server declines" "$(decline "$two")" "declined"
expect "the refusal goes until it is answered" "$(broken "$b" "$a")" "$(thrice order.declined)"
expect "declined on both, a draft again" "$(stands "$two")" "declined draft/declined"

# the withdrawal; a late copy of the order makes no draft any more
expect "it is sent again" "$(send "$two")" "sending"
late=$(take "$a")
hand "$b" "$late" >/dev/null
settle "$a" "$late" '{"outcome": "no_answer"}' >/dev/null
expect "taken back before the answer is known" "$(withdraw "$two")" "withdrawing"
expect "nothing overtakes the order" "$(take "$a")" ""
due "$a"
expect "the order first" "$(carry "$a" "$b")" "order.place duplicate delivered"
expect "the withdrawal goes until it is answered" "$(broken "$a" "$b")" "$(thrice order.withdraw)"
expect "a late copy of the order" "$(field "$(hand "$b" "$late")" outcome)" "duplicate"
expect "withdrawn on both" "$(stands "$two")" "withdrawn draft/withdrawn"

# a confirmation and a withdrawal under way at once, in both orders: what the second server confirmed first holds on both
for first in withdrawal confirmation; do
  three=$(order)
  send "$three" >/dev/null
  carry "$a" "$b" >/dev/null
  expect "confirmed there" "$(confirm "$three")" "confirmed"
  expect "taken back here" "$(withdraw "$three")" "withdrawing"
  if [[ $first == withdrawal ]]; then
    expect "the withdrawal comes too late" "$(carry "$a" "$b")" "order.withdraw confirmed_already delivered"
    expect "the confirmation follows" "$(carry "$b" "$a")" "order.confirmed applied delivered"
  else
    expect "the confirmation is there first" "$(carry "$b" "$a")" "order.confirmed applied delivered"
    expect "the withdrawal follows or was given up" "$(carry "$a" "$b" | sed 's/^nothing$/order.withdraw confirmed_already delivered/')" "order.withdraw confirmed_already delivered"
  fi
  expect "the $first first: confirmed on both" "$(stands "$three")" "confirmed sent/confirmed"
done

# both in the same moment: one of them holds, and both sides say which
four=$(order)
send "$four" >/dev/null
carry "$a" "$b" >/dev/null
withdraw "$four" >/dev/null
message=$(take "$a")
sale=$(there "$four" sales_order_id) terms=$(there "$four" fingerprint)
hand "$b" "$message" >"$scratch/one" & one_pid=$!
confirm_as "$sale" "$terms" >"$scratch/two" 2>&1 & two_pid=$!
wait "$one_pid"
# too late, the draft is gone with the withdrawal
wait "$two_pid" || [[ "$(<"$scratch/two")" =~ DKR22:|DKU04: ]] || { cat "$scratch/two" >&2; exit 1; }
settle "$a" "$message" "$(<"$scratch/one")" >/dev/null
carry "$b" "$a" >/dev/null
case "$(stands "$four")" in
  "confirmed sent/confirmed" | "withdrawn draft/withdrawn") ;;
  *) echo "::error::both at once: '$(stands "$four")'" >&2; exit 1 ;;
esac

# an answer that arrives before the first server knows that its order did
five=$(order)
send "$five" >/dev/null
expect "the answer to the order is lost" "$(carry "$a" "$b" lost)" "order.place applied pending"
confirm "$five" >/dev/null
expect "the confirmation is faster" "$(carry "$b" "$a")" "order.confirmed applied delivered"
due "$a"
expect "the order again" "$(carry "$a" "$b")" "order.place duplicate delivered"
expect "still confirmed" "$(stands "$five")" "confirmed sent/confirmed"

# the second business moves with an order under way: it counts once, and the old keys count for nothing
six=$(order)
send "$six" >/dev/null
old=$(take "$a")
expect "the order arrives before the move" "$(field "$(hand "$b" "$old")" outcome)" "applied"
settle "$a" "$old" '{"outcome": "no_answer"}' >/dev/null
serves "$b" "$(uid)" https://b.example.org
text=$(person "$a" "select public.remote_link_renew_v1(:'link', gen_random_uuid()) ->> 'link_text';" "link=$link")
accept "$seller" "$customer" >/dev/null
expect "new keys with an order under way" "$(carry "$b" "$a")" "link.claim applied delivered"
agree >/dev/null
due "$a"
expect "the agreement does not wait behind the order" "$(carry "$a" "$b")" "link.agreed applied delivered"
due "$a"
expect "the order with the new keys counts once" "$(carry "$a" "$b" twice)" "order.place duplicate duplicate delivered"
expect "the order with the old keys" "$(field "$(hand "$b" "$old")" outcome)" "unauthorized"
expect "confirmed after the move" "$(confirm "$six")" "confirmed"
expect "told with the new keys" "$(carry "$b" "$a")" "order.confirmed applied delivered"
expect "confirmed on both after the move" "$(stands "$six")" "confirmed sent/confirmed"

expect "nothing is left of the orders" "$(carry "$a" "$b")/$(carry "$b" "$a")" "nothing/nothing"
expect "as many exchanges here as there" "$(counted "$a" remote_orders)" "$(counted "$b" remote_orders)"
expect "no bill, no goods and no payment was made" "$(for t in invoices stock_movements customer_order_payments; do counted "$a" "$t"; counted "$b" "$t"; done | xargs)" "0 0 0 0 0 0"
echo "orders between two servers: one order, one draft, one answer, with messages lost, sent twice, crossing, late and under new keys"
