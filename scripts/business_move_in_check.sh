#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# One business goes out of one database and into another (scripts/business_move.py in). First everything that must not pass, each time
# with the other database as before: a connection that breaks in the middle, an id taken, a changed copy, a key that leads out of the
# business, a person of this server. An order it still has open with a neighbour stops it before, a finished one does not. Then the business comes in, whole and at rest, a second run changes nothing, and what is written
# there goes on to where it came from: a record of the first server is found by its reference, and only by somebody who may see it.
#
# The two databases are copies nobody else uses meanwhile; what is put there is taken away at the end.
set -euo pipefail
usage='usage: business_move_in_check.sh DATABASE_URL OTHER_DATABASE_URL'
a=${1:?$usage}
b=${2:?$usage}
[[ "$a" != "$b" ]] || { echo "::error::a move needs two databases" >&2; exit 1; }
cd "$(dirname "${BASH_SOURCE[0]}")/.."
scratch=$(mktemp -d)
servers=()
owner=00000000-0000-4000-8000-00000000d0e1
elsewhere=00000000-0000-4000-8000-00000000d0e2
anna=00000000-0000-4000-8000-00000000d0f1
stranger=00000000-0000-4000-8000-00000000d0e3
place=00000000-0000-4000-8000-00000000d0f2
# shellcheck source=scripts/lib/business_move_shared.sh
check='business move in' && . scripts/lib/business_move_shared.sh
cleanup() {
  local original_status=$?
  { take_away "$a" && take_away "$b"; } || { echo "::error::the databases were not left as they were" >&2; original_status=1; }
  [[ ${#servers[@]} == 0 ]] || kill "${servers[@]}" 2> /dev/null || true
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT

take_away "$a"
take_away "$b"
psql "$a" -X -q -v ON_ERROR_STOP=1 < supabase/restore/seed.sql > /dev/null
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
# A record kept whole as JSON: who did it beside the business itself. The business is no person because both stand in one text.
sql "$a" "insert into public.services (workspace_id, company_id, name, price_cents, value_changes)
select w.id, w.company_id, 'Kept as it was', 100, jsonb_build_object('price_cents', jsonb_build_object('at', now(), 'by', w.created_by, 'of', w.id)) from public.workspaces w where w.id = '$business';" > /dev/null
sign_up "$b" "$owner" move-owner
sign_up "$b" "$stranger" move-stranger
sql "$b" "insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values ('$elsewhere', 'Move elsewhere', 'FR', 'EUR', 'Europe/Paris', '$owner');" > /dev/null

# It bought from its neighbour on the first server: an order of the two with both documents, over a link of each side, and an invoice
# that came over it.
neighbour=$(sql "$a" "select id from public.workspaces where name = 'Restore B';")
sql "$a" "insert into public.members (id, workspace_id, status) values ('00000000-0000-4000-8000-00000000d1a0', '$neighbour', 'customer');
insert into public.suppliers (id, workspace_id, supplier_number, name) values ('00000000-0000-4000-8000-00000000d1a1', '$business', 'S-1', 'Neighbour');
insert into public.billing_party_links (id, workspace_id, member_id, target_workspace_id, state, request_id, decided_at)
values ('00000000-0000-4000-8000-00000000d1a2', '$neighbour', '00000000-0000-4000-8000-00000000d1a0', '$business', 'confirmed', gen_random_uuid(), now());
insert into public.party_links (id, workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id, decided_at)
values ('00000000-0000-4000-8000-00000000d1a3', '$business', 'supplier', '00000000-0000-4000-8000-00000000d1a1', '$neighbour', 'confirmed', gen_random_uuid(), now());
insert into public.customer_orders (id, workspace_id, subject_member_id, reference, status) values ('00000000-0000-4000-8000-00000000d1a4', '$neighbour', '00000000-0000-4000-8000-00000000d1a0', 'SO-MOVE-7', 'confirmed');
insert into public.purchase_orders (id, workspace_id, year, number, supplier_id, state, currency, created_by_member_id, sent_at, sent_via)
select '00000000-0000-4000-8000-00000000d1a5', '$business', 2026, 9004, '00000000-0000-4000-8000-00000000d1a1', 'sent', 'EUR', m.id, now(), 'print'
  from public.members m where m.workspace_id = '$business' and m.is_owner limit 1;
insert into public.interworkspace_orders (workspace_id, buyer_workspace_id, billing_link_id, party_link_id, origin, sales_order_id, purchase_order_id, state, document_revision, payload, digest, proposed_request_id, answered_at)
values ('$neighbour', '$business', '00000000-0000-4000-8000-00000000d1a2', '00000000-0000-4000-8000-00000000d1a3', 'sales_order', '00000000-0000-4000-8000-00000000d1a4', '00000000-0000-4000-8000-00000000d1a5',
  'linked', 1, '{}', 'x', gen_random_uuid(), now());
insert into public.einvoice_inbox (workspace_id, origin, source_invoice_id, link_id, lines, document_type, invoice_number, issue_date, currency, supplier_name, supplier_id, net_cents, tax_cents, gross_cents)
values ('$business', 'linked', gen_random_uuid(), '00000000-0000-4000-8000-00000000d1a3', '[]', '380', 'NEIGHBOUR-1', '2026-12-01', 'EUR', 'Neighbour', '00000000-0000-4000-8000-00000000d1a1', 1000, 200, 1200);" > /dev/null
move "$a" out "$business" "$scratch/tied"
ends 'an open order with a neighbour' 1 "sales order SO-MOVE-7 of the business $neighbour, purchase order 2026-9004 of this business"
[[ ! -e "$scratch/tied" ]] || fail 'a refused copy left a folder'
sql "$a" "update public.customer_orders set status = 'invoiced' where id = '00000000-0000-4000-8000-00000000d1a4';
update public.purchase_orders set state = 'received' where id = '00000000-0000-4000-8000-00000000d1a5';
update public.billing_party_links set state = 'revoked', revoked_at = now() where id = '00000000-0000-4000-8000-00000000d1a2';
update public.party_links set state = 'revoked', revoked_at = now() where id = '00000000-0000-4000-8000-00000000d1a3';" > /dev/null
theirs="select md5(string_agg(o::text, ',')) from public.interworkspace_orders o where o.workspace_id = '$neighbour';"
shared=$(sql "$a" "$theirs")

move "$a" out "$business" "$scratch/copy"
ends 'a business with a finished order is copied' 0
[[ -n "$shared" && "$shared" == "$(sql "$a" "$theirs")" ]] || fail 'the neighbour lost its finished order'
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
# A sum changed in the copy: every row is as in the copy, and only the figures of the old server know better.
refused 'a sum that was changed' 1 'the sheet for the owner differs' "put('ledger_entries', 'amount_cents', '7')"
[[ "$(grep -c '^! ' "$scratch/changed/owner-sheet-new-server.txt")" -ge 1 ]] || fail 'the sheet does not mark the sum that differs'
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
# An id that another record of this server has.
sql "$b" "insert into public.levels (id, workspace_id, name) values ('$(sql "$a" "select id from public.levels where workspace_id = '$business' limit 1;")', '$elsewhere', 'Upstairs');"
before=$(sql "$b" "$rest")
refused 'an id that is taken there' 1 'levels (id): 1' ''
sql "$b" "delete from public.levels where workspace_id = '$elsewhere';"
before=$(sql "$b" "$rest")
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
# Its own order and the invoice of the neighbour came; what the two shared did not. That each figure is equal the script compared itself.
own="select concat_ws('|', (select p.reference || ' ' || p.state from public.purchase_orders p where p.workspace_id = '$business' and p.number = 9004),
  (select i.invoice_number || ' ' || i.gross_cents || ' ' || i.source_invoice_id from public.einvoice_inbox i where i.workspace_id = '$business' and i.origin = 'linked'));"
[[ "$(sql "$b" "$own")" == '2026-9004 received|NEIGHBOUR-1 1200 '?* && "$(sql "$b" "$own")" == "$(sql "$a" "$own")" ]] || fail 'its own documents of the finished order did not come'
[[ "$(sql "$b" "select (select count(*) from public.interworkspace_orders) + (select count(*) from public.party_links where workspace_id = '$business');")" == 0 ]] || fail 'a row of two businesses came along'
# The two sheets for the owner: the same but for the lines of server and day, and with the figures the app shows.
diff <(sed 4,5d "$scratch/copy/owner-sheet-old-server.txt") <(sed 4,5d "$scratch/copy/owner-sheet-new-server.txt") || fail 'the two sheets for the owner differ'
[[ -z "$(find "$scratch/copy" -name 'owner-sheet-*' -perm +077 2> /dev/null || find "$scratch/copy" -name 'owner-sheet-*' -perm /077)" ]] || fail 'others can read the sheet'
shown=$(sql "$b" "begin;
do \$\$ begin perform set_config('request.jwt.claims', '{\"sub\": \"$owner\", \"role\": \"authenticated\"}', true); end \$\$;
select (public.stock_valuation_v1('$business') ->> 'known_total_minor')::bigint || ' ' || (select coalesce(sum((r ->> 'receivable_cents')::bigint), 0)
  from jsonb_array_elements(public.business_receivables_summary_v1('$business') -> 'rows') r);
rollback;")
on_sheet=$(python3 -c "import json, sys
money = json.load(open(sys.argv[1]))['figures']['rooms'][sys.argv[2]]['money']
print(*(sum(money[k].values()) for k in ('stock', 'open')))" "$scratch/copy/manifest.json" "$business")
[[ "$shown" == "$on_sheet" ]] || fail "stock and open amounts are $shown in the app and $on_sheet on the sheet"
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

# An example business: its people are made up, and the operator says whose sign-in each of them has here. Not without an account kept for
# examples, not for somebody who is no member, and not for the owner, who is named otherwise.
here=00000000-0000-4000-8000-00000000d0e5
sign_up "$b" "$here" move-anna-here
before=$(sql "$b" "$rest")
# example LABEL CODE WORDS LINE: the copy comes with these example people, or does not and nothing is left behind.
example() {
  printf '%s\n' "$4" > "$scratch/people"
  move "$b" in "$scratch/copy" --owner "$owner" --example-people "$scratch/people"
  ends "$1" "$2" "$3"
  [[ "$2" == 0 || "$(sql "$b" "select count(*) from public.workspaces where id = '$business';")" == 0 ]] || fail "$1: something was left behind"
}
example 'a file that names one person twice' 2 'twice' "$anna $here"$'\n'"$stranger $here"
example 'a file without pairs' 2 'one line for each' "$anna"
example 'an example person who is no member' 1 'not of a member' "$elsewhere $here"
example 'the owner among the example people' 1 'given as --owner' "$anna $owner"
example 'an account that is not there' 1 'not made up' "$anna $elsewhere"
sql "$b" "update auth.users set email = 'anna@deskilo.test.org' where id = '$here';"
example 'an account somebody could own' 1 'not made up' "$anna $here"
sql "$b" "update auth.users set email = 'move-anna-here@deskilo.test' where id = '$here';"
example 'an example business comes in with its people' 0 'arrived' "$anna $here"
[[ "$said" == *'0 person(s) come without a sign-in; 0 row(s) wait'* ]] || fail "somebody of the example waits: $said"
[[ "$(sql "$b" "select (select user_id from public.members where id = '$place') || ' ' || (select count(*) from public.workspace_favorites where workspace_id = '$business' and user_id = '$here')
  || ' ' || (select count(*) from public.moved_people where old_user_id = '$anna' and new_user_id = '$here' and confirmed_at is not null);")" == "$here 1 1" ]] || fail 'the member of the example has no sign-in here'
[[ "$(sql "$b" "select reason from public.businesses_at_rest where workspace_id = '$business';")" == arrived ]] || fail 'the example does not rest'
example 'a second run with its people' 0 'already here' "$anna $here"
move "$b" in "$scratch/copy" --owner "$owner"
ends 'a second run that forgets its people' 1 'no longer as it came'
move_id=$(sql "$b" "select id from public.business_moves where workspace_id = '$business';")
taken "$move_id" 'Restore A'
ends 'the example is taken away' 0 'taken away'
[[ "$before" == "$(sql "$b" "$rest")" ]] || fail 'not only the example was taken away'
sql "$b" "delete from public.profiles where id = '$here'; delete from auth.users where id = '$here';" > /dev/null
before=$(sql "$b" "$rest")

# With its files: two small storage services stand beside the databases and keep a row there for each file, as a real one does.
SERVICE=files-of-the-check
# storage NAME DATABASE: starts one and leaves its address in the file NAME.url.
storage() {
  mkdir "$scratch/$1"
  python3 -B scripts/lib/storage_stand_in.py "$scratch/$1" "$SERVICE" "$2" > "$scratch/$1.url" &
  servers+=($!)
  for _ in $(seq 50); do [[ ! -s "$scratch/$1.url" ]] || return 0; sleep 0.1; done
  fail "the storage service $1 did not start"
}
storage storage-a "$a"
storage storage-b "$b"
at_a=$(cat "$scratch/storage-a.url") at_b=$(cat "$scratch/storage-b.url")
curl -sf -o /dev/null -H "apikey: $SERVICE" -H "Authorization: Bearer $SERVICE" -H 'Content-Type: image/png' --data-binary 'a plan' \
  "$at_a/storage/v1/object/floor-plans/$business/Plan%20S%C3%BCd" || fail 'the file could not be put'
files_at_b() { sql "$b" "select count(*) from storage.objects where name like '$business/%';"; }
export BUSINESS_MOVE_SERVICE_KEY="$SERVICE" BUSINESS_MOVE_STORAGE_URL="$at_a"
move "$a" out "$business" "$scratch/with-files"
ends 'the files are copied' 0 '1 files of the business are in it'
export BUSINESS_MOVE_STORAGE_URL="$at_b"
PATH="$scratch/bin:$PATH" move "$b" in "$scratch/with-files" --owner "$owner"
ends 'the connection breaks after the files' 2
[[ "$(files_at_b)" == 1 && "$(sql "$b" "select count(*) from public.workspaces where id = '$business';")" == 0 ]] || fail 'a broken run left more than files'
move "$b" clear-files "$scratch/with-files"
ends 'the files of a broken run are taken away' 0 'taken away: 1 file(s)'
[[ "$(files_at_b)" == 0 ]] || fail 'a file stayed'
move "$b" in "$scratch/with-files" --owner "$owner"
ends 'the business comes in with its files' 0 '1 file(s), each read back and compared; 1 of them written now'
move "$b" in "$scratch/with-files" --owner "$owner"
ends 'a second run with files' 0 'already here'
move "$b" clear-files "$scratch/with-files"
ends 'the files of a business that is there' 1 'owns the folder'
move_id=$(sql "$b" "select id from public.business_moves where workspace_id = '$business';")
move "$b" clear "$move_id" < /dev/null
ends 'taken away without a word on its files' 1 '--folder'
move "$b" clear "$move_id" --folder "$scratch/with-files" <<< 'Restore A'
ends 'the business is taken away with its files' 0 'taken away: 1 file(s)'
[[ "$(files_at_b)" == 0 && "$before" == "$(sql "$b" "$rest")" ]] || fail 'not only the business and its files were taken away'
move "$b" clear "$move_id" --folder "$scratch/with-files" < /dev/null
ends 'taken away twice' 0 'gone already'
unset BUSINESS_MOVE_SERVICE_KEY BUSINESS_MOVE_STORAGE_URL
sql "$a" "begin; select set_config('storage.allow_delete_query', 'true', true); delete from storage.objects where name like '$business/%'; commit;" > /dev/null

move "$b" in "$scratch/copy" --owner "$owner"
ends 'the business comes in again' 0 'arrived'

# On to a third server: the first one, emptied of the business and of its people. A record made on the first is found by its
# reference, with a line for each move, and only by somebody who may see it.
level=$(sql "$a" "select id from public.levels where workspace_id = '$business' limit 1;")
first=$(sql "$b" "select from_server from public.business_moves where workspace_id = '$business';")
move "$b" out "$business" "$scratch/onward"
ends 'the business is copied from the second server' 0
take_away "$a"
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
# The two databases are copies of one and have one number as a server; 1504_a_business_arrives.sql tells two servers apart.
[[ "$(sql "$a" "select count(distinct o.move_id) from public.business_moves m join public.record_origins o on o.move_id = m.id where o.record_id = '$level';")" == 2 ]] || fail 'the first origin is lost'
[[ "$(found "$third" "$first")" == true ]] || fail 'a record of the first server is not found on the third'
[[ "$(found "$stranger" "$first")" == false ]] || fail 'somebody is told about a record that is not theirs'
echo "business move in: one business came in, was taken away, came in again and went on to a third server"
