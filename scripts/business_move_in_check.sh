#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# One business goes out of one database and into another (scripts/business_move.py in). First everything that must not pass, each time
# with the other database as before: a connection that breaks in the middle, an id taken, a changed copy, a key that leads out of the
# business, a person of this server. Then the business comes in, whole and at rest, a second run changes nothing, and what is written
# there goes on to where it came from: a record of the first server is found by its reference, and only by somebody who may see it.
#
# The two databases are copies nobody else uses meanwhile; the second is left with the business that came in.
set -euo pipefail
usage='usage: business_move_in_check.sh DATABASE_URL OTHER_DATABASE_URL'
a=${1:?$usage}
b=${2:?$usage}
[[ "$a" != "$b" ]] || { echo "::error::a move needs two databases" >&2; exit 1; }
cd "$(dirname "${BASH_SOURCE[0]}")/.."
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
owner=00000000-0000-4000-8000-00000000d0e1
elsewhere=00000000-0000-4000-8000-00000000d0e2
anna=00000000-0000-4000-8000-00000000d0f1
stranger=00000000-0000-4000-8000-00000000d0e3
place=00000000-0000-4000-8000-00000000d0f2

# sql DATABASE TEXT: what the text answers.
sql() { psql "$1" -X -qAt -v ON_ERROR_STOP=1 <<< "$2"; }
fail() { echo "::error::business move in: $*" >&2; exit 1; }
# move DATABASE ARGUMENT...: runs the script there; its words in said, its exit in code.
move() {
  local db=$1
  shift
  code=0
  said=$(BUSINESS_MOVE_DATABASE_URL="$db" python3 -B scripts/business_move.py "$@" 2>&1) || code=$?
}
# ends LABEL CODE [WORDS]: the last run ended so and said these words.
ends() {
  [[ "$code" == "$2" && "$said" == *"${3:-}"* ]] || fail "$1: expected exit $2 with '${3:-}', got exit $code: $said"
  echo "$1: as expected"
}
# sign_up DATABASE ID NAME: a confirmed sign-in.
sign_up() {
  sql "$1" "insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('$2', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$3@deskilo.test', '', now(), now(), now());
insert into public.profiles (id) values ('$2') on conflict do nothing;" > /dev/null
}

[[ "$(sql "$a" "select count(*) from public.workspaces where name = 'Restore A';")" == 1 ]] || psql "$a" -X -q -v ON_ERROR_STOP=1 < supabase/restore/seed.sql > /dev/null
business=$(sql "$a" "select id from public.workspaces where name = 'Restore A';")
# What the seed has no reason to know: a member with a sign-in and a favourite, and an invoice signed as the app does it.
sign_up "$a" "$anna" move-anna
sql "$a" "update public.profiles set first_name = E'An\\\\na', last_name = 'Berg', street = 'Weg 1', city = 'Bonn', country_code = 'DE' where id = '$anna';
begin;
set local session_replication_role = replica;
insert into public.members (id, workspace_id, company_id, user_id, status, person_id, managed_by)
select '$place', w.id, w.company_id, '$anna', 'active', (select person_id from public.members where workspace_id = w.id and is_owner limit 1), w.created_by
  from public.workspaces w where w.id = '$business';
insert into public.workspace_favorites (workspace_id, workspace_network_id, company_id, user_id)
select w.id, w.network_id, w.company_id, u from public.workspaces w, unnest(array['$anna'::uuid, w.created_by]) u where w.id = '$business';
update public.invoices v set signature_algo = 1, signature = encode(extensions.digest(convert_to(concat_ws('|', v.id::text, v.number,
  v.workspace_id::text, v.member_id::text, v.member_name, v.member_address, v.workspace_name, coalesce(v.workspace_address, ''), v.issuer_name,
  v.period, v.lines::text, v.total_cents::text, v.currency, v.issued_at::date::text, coalesce(v.replaces_invoice_id::text, ''),
  coalesce(v.replaces_number, ''), coalesce(v.details::text, ''), v.parties::text, v.vat_totals::text, v.kind), 'UTF8'), 'sha256'), 'hex')
 where v.workspace_id = '$business';
commit;" > /dev/null
sign_up "$b" "$owner" move-owner
sign_up "$b" "$stranger" move-stranger
sql "$b" "insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values ('$elsewhere', 'Move elsewhere', 'FR', 'EUR', 'Europe/Paris', '$owner');" > /dev/null

move "$a" out "$business" "$scratch/copy"
ends 'a business is copied' 0
grep -q '"verified"' "$scratch/copy/manifest.json" || fail 'the copy does not say how its invoice is judged'

# Every row of every table that is not of the business, before and after.
rest="select md5(string_agg(c.relname || (xpath('/row/n/text()', query_to_xml(format('select md5(coalesce(string_agg(t::text, chr(10) order by t::text collate \"C\"), '''')) as n from public.%I t where to_jsonb(t) ->> ''workspace_id'' is distinct from ''$business'' and to_jsonb(t) ->> ''id'' is distinct from ''$business''', c.relname), false, true, '')))[1]::text, ',' order by c.relname collate \"C\"))
  from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and c.relname not in ('directory_people', 'member_preference_overrides', 'member_employment', 'conversation_participants');"
before=$(sql "$b" "$rest")
# refused LABEL CODE WORDS PYTHON: a copy changed so, with its sums made right again, leaves the other database as it was.
refused() {
  rm -rf "$scratch/changed"
  cp -R "$scratch/copy" "$scratch/changed"
  python3 - "$scratch/changed" "$4" << 'PY'
import hashlib, json, pathlib, sys
folder = pathlib.Path(sys.argv[1])
m = json.loads((folder / 'manifest.json').read_text())
def put(table, column, value):
    file, t = folder / 'tables' / f'{table}.copy', m['tables'][table]
    rows = [line.split('\t') for line in file.read_text().splitlines()]
    rows[0][t['columns'].index(column)] = value
    file.write_text(''.join('\t'.join(row) + '\n' for row in rows))
    t['sha256'] = hashlib.sha256(file.read_bytes()).hexdigest()
def swap(table, old, new):
    file = folder / 'tables' / f'{table}.copy'
    text = file.read_text()
    assert old in text
    file.write_text(text.replace(old, new))
    m['tables'][table]['sha256'] = hashlib.sha256(file.read_bytes()).hexdigest()
exec(sys.argv[2])
(folder / 'manifest.json').write_text(json.dumps(m))
PY
  move "$b" in "$scratch/changed" --owner "$owner"
  ends "$1" "$2" "$3"
  [[ "$(sql "$b" "select count(*) from public.workspaces where id = '$business';")" == 0 && "$before" == "$(sql "$b" "$rest")" ]] || fail "$1: something was left behind"
}

# What does not pass.
for name in server made_at; do
  refused "a $name that is none" 2 'manifest' "m['$name'] = 'x' + chr(9) + 'y'"
  refused "a $name with a line end" 2 'manifest' "m['$name'] += chr(10) + chr(92) + '.' + chr(10)"
done
refused 'a server id written otherwise' 2 'manifest' "m['server'] = m['server'].upper() + ' '"
refused 'a sum that is none' 2 'manifest' "m['tables']['seats']['sha256'] = 7"
refused 'a row of another business' 1 'levels.workspace_id' "put('levels', 'workspace_id', '$elsewhere')"
refused 'a row of a business that is nowhere' 1 'levels.workspace_id' "put('levels', 'workspace_id', '00000000-0000-4000-8000-00000000d0f8')"
refused 'a setting of the server' 1 'setting_values.workspace_id' "put('setting_values', 'workspace_id', chr(92) + 'N')"
refused 'another business in a text' 1 'levels.name' "put('levels', 'name', 'of $elsewhere')"
refused 'a key that leads nowhere' 1 'seats (desk_id)' "put('seats', 'desk_id', '00000000-0000-4000-8000-00000000d0f9')"
refused 'an old sign-in where no list expects it' 1 'levels.name' "put('levels', 'name', 'by $anna')"
refused 'an invoice that was changed' 1 'signature' "put('invoices', 'total_cents', '999999')"
refused 'a counter far away' 1 'invoice_qrr_seq' "m['sequences']['invoice_qrr_seq'] = 2 ** 62"
refused 'a value the table does not take' 2 '23514' "put('members', 'status', 'king')"
# A group and a person of this server.
group=$(sql "$b" "insert into public.organisations (head_workspace_id, name) values ('$elsewhere', 'Group') returning id;")
before=$(sql "$b" "$rest")
refused 'a group of this server' 1 'organisation' "put('workspaces', 'organisation_id', '$group')"
refused 'a person of this server in a stamp' 1 'levels.created_by_user' "put('levels', 'created_by_user', '$stranger')"
refused 'a person of this server in a kept column' 1 'setting_values.changed_by' "put('setting_values', 'changed_by', '$stranger')"
refused 'a person of this server in a text' 1 'levels.name' "put('levels', 'name', 'by $stranger')"
refused 'a person of this server in a row that waits' 1 'workspace_favorites' "put('workspace_favorites', 'user_id', '$stranger')"
refused 'a member with the id of an account of this server' 1 'members.user_id' "swap('members', '$anna', '$stranger')"
refused 'the same id in capitals in a text' 1 'levels.name' "put('levels', 'name', 'by ' + '$stranger'.upper())"
refused 'the same id without hyphens in a text' 1 'levels.name' "put('levels', 'name', 'by{' + '$stranger'.replace('-', '') + '}')"
refused 'the same id written with an escape' 1 'setting_values.value' "put('setting_values', 'value', chr(34) + chr(92) * 2 + 'u0030' + '$stranger'[1:].upper() + chr(34))"
refused 'another business in capitals in a text' 1 'levels.name' "put('levels', 'name', 'of ' + '$elsewhere'.upper())"
refused 'an id in capitals where an id stands' 2 'levels.created_by_user' "put('levels', 'created_by_user', '$stranger'.upper())"
refused 'an id without hyphens in a row that waits' 2 'workspace_favorites.user_id' "swap('workspace_favorites', '$anna', '$stranger'.replace('-', ''))"
# A connection that breaks while the rows go in.
mkdir "$scratch/bin"
printf '#!/bin/sh\nsed -u "/^copy public..seats/q" | "%s" "$@"\n' "$(command -v psql)" > "$scratch/bin/psql"
chmod +x "$scratch/bin/psql"
PATH="$scratch/bin:$PATH" move "$b" in "$scratch/copy" --owner "$owner"
ends 'the connection breaks' 2
[[ "$(sql "$b" "select count(*) from public.workspaces where id = '$business';")" == 0 && "$before" == "$(sql "$b" "$rest")" ]] || fail 'a broken run left something'

# In, whole and at rest.
high=$(sql "$b" "select nextval('public.invoice_qrr_seq');")
move "$b" in "$scratch/copy" --owner "$owner"
ends 'the business comes in' 0 'each read back and compared'
echo "$said" | head -3
[[ "$before" == "$(sql "$b" "$rest")" ]] || fail 'something of another business changed'
[[ "$(sql "$b" "select reason from public.businesses_at_rest where workspace_id = '$business';")" == arrived ]] || fail 'it does not rest'
[[ "$(sql "$b" "select nextval('public.invoice_qrr_seq');")" -gt "$high" ]] || fail 'a counter went back'
[[ "$(sql "$b" "select user_id is null, managed_name <> '', (select identity ->> 'first_name' from public.managed_identities where member_id = m.id) from public.members m where id = '$place';")" == 't|t|An\na' ]] || fail 'a member did not come with name and address'
[[ "$(sql "$b" "select count(*) from public.moved_rows_waiting where table_name = 'workspace_favorites' and old_user_id = '$anna';")" == 1 ]] || fail 'the favourite of a person does not wait'
! sql "$b" "update public.levels set name = 'awake' where workspace_id = '$business';" > /dev/null 2>&1 || fail 'somebody can write to it'
move "$b" in "$scratch/copy" --owner "$owner"
ends 'a second run' 0 'already here'
# Taken away again, and only it: not without its name, not by the number of another business, and nothing else goes.
move_id=$(sql "$b" "select id from public.business_moves where workspace_id = '$business';")
taken() { code=0; said=$(BUSINESS_MOVE_DATABASE_URL="$b" python3 -B scripts/business_move.py clear "$1" 2>&1 <<< "$2") || code=$?; }
taken "$move_id" 'Restore B'
ends 'taken away under another name' 1 'not its name'
taken "$elsewhere" 'Move elsewhere'
ends 'a business that never came in' 1 'no such move'
sql "$b" "update public.businesses_at_rest set reason = 'other' where workspace_id = '$business';"
taken "$move_id" 'Restore A'
ends 'a business that has started' 1 'has started'
sql "$b" "update public.businesses_at_rest set reason = 'arrived' where workspace_id = '$business';"
taken "$move_id" 'Restore A'
ends 'the business is taken away' 0 'taken away'
[[ "$(sql "$b" "select count(*) from public.workspaces where id = '$business';")" == 0 && "$before" == "$(sql "$b" "$rest")" ]] || fail 'not only the business was taken away'
move "$b" in "$scratch/copy" --owner "$owner"
ends 'the business comes in again' 0 'arrived'

# On to a third server: the first one, emptied of the business and of its people. A record made on the first is found by the
# reference of the first, a record made on the second by that of the second, and only by somebody who may see it.
level=$(sql "$a" "select id from public.levels where workspace_id = '$business' limit 1;")
first=$(sql "$b" "select from_server from public.business_moves where workspace_id = '$business';")
move "$b" out "$business" "$scratch/onward"
ends 'the business is copied from the second server' 0
sql "$a" "begin;
set local session_replication_role = replica;
do \$\$
declare t record; people uuid[] := array(select user_id from public.members where workspace_id = '$business' and user_id is not null);
begin
  for t in select c.relname as name, a.attname as col from pg_class c join pg_attribute a on a.attrelid = c.oid
            where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and a.attname in ('workspace_id', 'member_id') and not a.attisdropped
            order by a.attname = 'workspace_id' loop
    if t.col = 'workspace_id' then execute format('delete from public.%I where workspace_id = \$1', t.name) using '$business'::uuid;
    else execute format('delete from public.%I where member_id in (select id from public.members where workspace_id = \$1)', t.name) using '$business'::uuid; end if;
  end loop;
  delete from public.workspaces where id = '$business';
  delete from public.profiles where id = any(people);
  delete from auth.users where id = any(people);
end \$\$;
commit;" > /dev/null
third=00000000-0000-4000-8000-00000000d0e4
sign_up "$a" "$third" move-third
sign_up "$a" "$stranger" move-stranger
move "$a" in "$scratch/onward" --owner "$third"
ends 'the business comes to a third server' 0 'arrived'
# found PERSON SERVER: what the person is told about the level by the reference of the server.
found() {
  sql "$a" "begin;
set local role authenticated;
do \$\$ begin perform set_config('request.jwt.claims', '{\"sub\": \"$1\", \"role\": \"authenticated\"}', true); end \$\$;
select public.record_by_origin('$2', 'levels', '$level') ->> 'found';
rollback;"
}
[[ "$(sql "$a" "select count(*) from public.business_moves where workspace_id = '$business';")" == 2 ]] || fail 'the first origin is lost'
[[ "$(found "$third" "$first")" == true ]] || fail 'a record of the first server is not found on the third'
[[ "$(found "$stranger" "$first")" == false ]] || fail 'somebody is told about a record that is not theirs'
echo "business move in: one business came in, was taken away, came in again and went on to a third server"
