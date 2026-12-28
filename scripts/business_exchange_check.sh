#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Two businesses on two servers connect, each in a database of its own, and this script is the way between them: it takes what
# one side has to send, hands headers and body to the other as the server function does, and gives the answer back. It loses an
# answer, hands a message over twice, also from two sessions at once, changes one, signs one with another key, moves one of the
# two to another address with new keys, and ends the link. After each step both sides say the same, and no message counts twice.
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
  { put_back "$a" "$config_a" && put_back "$b" "$config_b" && serves "$b" "$installation_b" ''; } >/dev/null ||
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
