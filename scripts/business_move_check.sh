#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# One business is copied out of one database and compared with another (scripts/business_move.py). The copy holds every row the
# database has, no stored secret and no print of a card, and it fits the empty server. Then what must not pass: an id taken
# there, another schema number, no room, no owner, the business itself there already, a stored secret in a free text, and a
# connection that breaks in the middle, which leaves no folder. Looking changes neither the server nor the copy.
#
# The business is that of supabase/restore/seed.sql, which gives rows to the tables the last line counts, not to every table.
# The two databases are copies nobody else uses meanwhile; what is put there is taken away at the end.
set -euo pipefail
usage='usage: business_move_check.sh DATABASE_URL OTHER_DATABASE_URL'
a=${1:?$usage}
b=${2:?$usage}
[[ "$a" != "$b" ]] || { echo "::error::a move needs two databases" >&2; exit 1; }
cd "$(dirname "${BASH_SOURCE[0]}")/.."
scratch=$(mktemp -d)
owner=00000000-0000-4000-8000-00000000d0e1
elsewhere=00000000-0000-4000-8000-00000000d0e2

# sql DATABASE TEXT: what the text answers.
sql() { psql "$1" -X -qAt -v ON_ERROR_STOP=1 <<< "$2"; }
fail() { echo "::error::business move: $*" >&2; exit 1; }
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
# take_away DATABASE: removes what this script puts there. Its posted records refuse a delete, so for this one transaction no
# trigger runs; only on a disposable copy.
take_away() {
  sql "$1" "begin;
set local session_replication_role = replica;
do \$\$
declare
  gone uuid[] := array(select id from public.workspaces where name in ('Restore A', 'Restore B', 'Move elsewhere'));
  members uuid[] := array(select id from public.members where workspace_id = any(gone));
  people uuid[] := array(select id from auth.users where email in ('restore-a@deskilo.test', 'restore-b@deskilo.test', 'move-owner@deskilo.test'));
  t record;
begin
  for t in select c.relname as name, bool_or(a.attname = 'workspace_id') as its_own from pg_class c join pg_attribute a on a.attrelid = c.oid
            where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and a.attname in ('workspace_id', 'member_id') and not a.attisdropped
            group by c.relname loop
    if t.its_own then execute format('delete from public.%I where workspace_id = any(\$1)', t.name) using gone;
    else execute format('delete from public.%I where member_id = any(\$1)', t.name) using members; end if;
  end loop;
  delete from public.workspaces where id = any(gone);
  delete from public.profiles where id = any(people);
  delete from auth.users where id = any(people);
end \$\$;
delete from vault.secrets where name = 'business_move_check';
commit;" > /dev/null
}
limit=$(sql "$b" "select public.setting_value(null, 'instance.max_businesses');")
schema=$(sql "$b" "select version from public.deskilo_schema_version;")
# there_again: the other database takes businesses and says its number as before.
there_again() {
  sql "$b" "update public.deskilo_schema_version set version = $schema;
select public.store_setting(null, 'instance.max_businesses', '${limit:-null}'::jsonb, 'business move check', null);" > /dev/null
}
cleanup() {
  local original_status=$?
  { there_again && take_away "$a" && take_away "$b"; } || { echo "::error::the databases were not left as they were" >&2; original_status=1; }
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT

take_away "$a"
take_away "$b"
psql "$a" -X -q -v ON_ERROR_STOP=1 < supabase/restore/seed.sql > /dev/null
business=$(sql "$a" "select id from public.workspaces where name = 'Restore A';")
# What the seed has no reason to know: one badge with a random code, one card with a number.
sql "$a" "insert into public.member_badges (workspace_id, member_id, token_hash, label, kind)
select workspace_id, id, k || '-print-of-the-check', k, k from public.members, unnest(array['qr', 'nfc']) k where workspace_id = '$business';"
sql "$b" "insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('$owner', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'move-owner@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values ('$elsewhere', 'Move elsewhere', 'FR', 'EUR', 'Europe/Paris', '$owner');"

# The copy.
move "$a" out "$business" "$scratch/copy"
ends 'a business is copied' 0 'member_badges: 1 rows stay behind'
# rows TABLE: how many rows of it the copy has.
rows() { python3 -c "import json, sys; print(json.load(open(sys.argv[1]))['tables'][sys.argv[2]]['rows'])" "$scratch/copy/manifest.json" "$1"; }
for t in workspaces members levels seats reservations invoices ledger_entries stock_movements purchase_order_lines counter_receipts; do
  id=workspace_id
  [[ $t != workspaces ]] || id=id
  there=$(sql "$a" "select count(*) from public.$t where $id = '$business';")
  [[ "$there" != 0 && "$(rows "$t")" == "$there" ]] || fail "$t: $there rows in the database, $(rows "$t") in the copy"
done
grep -rq 'qr-print-of-the-check' "$scratch/copy" || fail 'the badge with a random code is not in the copy'
! grep -rq 'nfc-print-of-the-check' "$scratch/copy" || fail 'the print of a card is in the copy'
[[ -z "$(find "$scratch/copy" -perm +077 2> /dev/null || find "$scratch/copy" -perm /077)" ]] || fail 'others can read the copy'

# A business at rest is copied like any other, and its copy says that it rested. The first copy says that it did not.
rests() { python3 -c "import json, sys; m = json.load(open(sys.argv[1])); print([(r['business'], r['reason']) for r in m['at_rest']], 'data_access_log' in m['written_at_rest'])" "$1/manifest.json"; }
[[ "$(rests "$scratch/copy")" == '[] True' ]] || fail "the first copy says $(rests "$scratch/copy")"
sql "$a" "insert into public.businesses_at_rest (workspace_id, reason) values ('$business', 'moving_away');"
move "$a" out "$business" "$scratch/resting"
ends 'a business at rest is copied' 0 'member_badges: 1 rows stay behind'
[[ "$(rests "$scratch/resting")" == "[('$business', 'moving_away')] True" ]] || fail "the copy says $(rests "$scratch/resting")"
sql "$a" "delete from public.businesses_at_rest where workspace_id = '$business';"
rm -r "$scratch/resting"

# It fits, and looking changes nothing. Every table is counted, before and after.
all_rows="select md5(string_agg(c.relname || (xpath('/row/n/text()', query_to_xml(format('select count(*) as n from public.%I', c.relname), false, true, '')))[1]::text, ',' order by c.relname))
  from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r';"
before="$(sql "$b" "$all_rows") $(find "$scratch/copy" | wc -l)"
move "$b" look "$scratch/copy" --owner "$owner"
ends 'the copy fits an empty server' 0 'fits'
[[ "$before" == "$(sql "$b" "$all_rows") $(find "$scratch/copy" | wc -l)" ]] || fail 'looking left something behind'

# The copy may come from somebody else: nothing in it is trusted. psql stands behind a door that keeps what it is asked.
mkdir "$scratch/door"
printf '#!/bin/sh\ntee -a "%s" | "%s" "$@"\n' "$scratch/asked" "$(command -v psql)" > "$scratch/door/psql"
chmod +x "$scratch/door/psql"
# Text with a quote, a command of psql and a line break is a value like any other: it is found on the other server, and no more.
value="it's \\\\! touch $scratch/ran
\\! touch $scratch/ran
\\\\'; drop table smuggled; --"
for side in "$a $business" "$b $elsewhere"; do
  sql "${side% *}" "begin;
set local session_replication_role = replica;
insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, company_id, payload)
select id, 'stock_low', 'created', gen_random_uuid(), gen_random_uuid(), company_id, jsonb_build_object('point', \$value\$$value\$value\$::text) from public.workspaces
 where id = '${side##* }';
commit;"
done
move "$a" out "$business" "$scratch/values"
ends 'a text that looks like a command is copied' 0
PATH="$scratch/door:$PATH" move "$b" look "$scratch/values" --owner "$owner"
ends 'and is compared as a value' 1 "events ((payload ->> 'point'::text)): 1"
[[ ! -e "$scratch/ran" ]] && ! grep -q 'touch' "$scratch/asked" || fail 'a value of the copy was taken for a command'
sql "$b" "delete from public.events where workspace_id = '$elsewhere';"
# spoiled LABEL WORDS PYTHON: the copy changed so, with its sums made right again, is refused before anything of it is asked.
spoiled() {
  rm -rf "$scratch/spoiled" "$scratch/asked"
  cp -R "$scratch/copy" "$scratch/spoiled"
  python3 - "$scratch/spoiled" "$3" << 'PY'
import hashlib, json, pathlib, sys
folder = pathlib.Path(sys.argv[1])
manifest = json.loads((folder / 'manifest.json').read_text())
levels, columns, file = manifest['tables']['levels'], manifest['columns']['levels'], folder / 'tables/levels.copy'
def sign():
    manifest['fingerprint'] = hashlib.sha256(json.dumps(manifest['columns'], sort_keys=True).encode()).hexdigest()
exec(sys.argv[2])
(folder / 'manifest.json').write_text(json.dumps(manifest))
PY
  PATH="$scratch/door:$PATH" move "$b" look "$scratch/spoiled" --owner "$owner"
  ends "$1" 2 "$2"
  ! grep -qE 'smuggled|jsonb_array_elements' "$scratch/asked" 2> /dev/null || fail "$1: something of the copy was asked"
}
bad="'text) as x from (select 1) y; create table smuggled (); --'"
spoiled 'a type with a command in it' 'levels' "levels['types'][levels['columns'].index('name')] = $bad"
spoiled 'the same in both places' 'columns' "levels['types'][levels['columns'].index('name')] = columns['name'][0] = $bad; sign()"
spoiled 'a table name with a quote' 'tables' "manifest['tables']['levels\" smuggled'] = manifest['tables'].pop('levels'); file.rename(file.with_name('levels\" smuggled.copy'))"
spoiled 'a column too many' 'levels' "levels['columns'].append('smuggled'); levels['types'].append('text'); file.write_text(file.read_text().replace('\n', '\tx\n')); levels['sha256'] = hashlib.sha256(file.read_bytes()).hexdigest()"
spoiled 'a value too many' 'levels' "file.write_text(file.read_text().replace('\n', '\tx\n')); levels['sha256'] = hashlib.sha256(file.read_bytes()).hexdigest()"
spoiled 'a file name with a path' 'tables' "manifest['tables']['../smuggled'] = manifest['tables'].pop('levels'); file.rename(folder / 'smuggled.copy')"
spoiled 'a link in place of a file' 'levels' "file.rename(folder.parent / 'smuggled.copy'); file.symlink_to(folder.parent / 'smuggled.copy')"
spoiled 'a file nobody expects' 'files' "(folder / 'tables/smuggled.copy').write_text('x')"
spoiled 'a changed fingerprint' 'fingerprint' "manifest['fingerprint'] = '0' * 64"
spoiled 'a manifest without end' 'manifest' "manifest['more'] = 'x' * 20_000_000"

# What does not fit.
move "$b" look "$scratch/copy"
ends 'no owner is named' 1 '--owner'
move "$b" look "$scratch/copy" --owner "$business"
ends 'the owner has no sign-in there' 1 'no confirmed sign-in'
move "$a" look "$scratch/copy"
ends 'the business is there already' 1 'on the server already'
level=$(sql "$a" "select id from public.levels where workspace_id = '$business' limit 1;")
sql "$b" "insert into public.levels (id, workspace_id, name) values ('$level', '$elsewhere', 'Upstairs');"
move "$b" look "$scratch/copy" --owner "$owner"
ends 'an id is taken' 1 'levels (id): 1'
sql "$b" "select public.store_setting(null, 'instance.max_businesses', to_jsonb(public.instance_business_count()), 'business move check', null);" > /dev/null
move "$b" look "$scratch/copy" --owner "$owner"
ends 'the server is full' 1 'the server is full'
sql "$b" "update public.deskilo_schema_version set version = version - 1;"
move "$b" look "$scratch/copy" --owner "$owner"
ends 'another schema number' 1 'bring the server to the same version'

# What is not copied, and leaves nothing.
secret="marked \"value\" $(uuidgen)"
sql "$a" "select vault.create_secret('$secret', 'business_move_check');
update public.levels set name = 'the key is $secret' where id = '$level';" > /dev/null
move "$a" out "$business" "$scratch/secret"
ends 'a stored secret in a text' 1 'levels.name'
[[ "$said" != *"$secret"* && ! -e "$scratch/secret" ]] || fail 'the secret was said, or its copy is still there'
sql "$a" "update public.levels set name = 'Ground' where id = '$level';"
mkdir "$scratch/bin"
printf '#!/bin/sh\n"%s" "$@" | head -c 200000\nexit 2\n' "$(command -v psql)" > "$scratch/bin/psql"
chmod +x "$scratch/bin/psql"
PATH="$scratch/bin:$PATH" move "$a" out "$business" "$scratch/broken"
ends 'the connection breaks' 2 'the connection broke'
[[ ! -e "$scratch/broken" ]] || fail 'a broken run left its folder'
rm "$scratch/copy/manifest.json"
move "$b" look "$scratch/copy" --owner "$owner"
ends 'a copy without its manifest' 2 'no manifest'
echo "business move: one business copied, compared and refused where it has to be"
