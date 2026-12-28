#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Two people act on one WhatsApp group at the same moment. pgTAP 1467 runs in one transaction and cannot show it; here each side is
# its own psql process on CI's disposable database.
#   (A) the second and the third report that the link does not work: the third WAITS, counts both, and there is one notice;
#   (B) a report of the link of now and a new link, in both orders: the second WAITS, and no notice is open for the new link;
#   (C) an old page saves the settings and somebody replaces the link, in both orders and in both old ways of writing: the second
#       WAITS, neither is stopped by a deadlock, and the column of the business holds the link of the marked group.
# A holder that never took its lock, or a contender that never waited, fails the script: nothing here can pass empty.
# Fresh ids per run; the database is disposable, so nothing is cleaned up.
set -euo pipefail
url=${1:?usage: whatsapp_groups_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
ws=$(uid); boss=$(uid); ada=$(uid); bob=$(uid); cid=$(uid)
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  touch "$scratch/go"
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
# as PERSON: what follows in the transaction runs as that person
as() { echo "select set_config('request.jwt.claims', '{\"sub\":\"$1\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"; }
# link N: the invitation with the number N
link() { echo "https://chat.whatsapp.com/RaceCode$1"; }
psql "$url" -X -q -v ON_ERROR_STOP=1 <<SQL
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select x, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', x || '@whatsapp-race.test', '', now(), now(), now()
  from unnest(array['$boss', '$ada', '$bob', '$cid']::uuid[]) x;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, whatsapp_group)
values ('$ws', 'WhatsApp race', 'FR', 'EUR', 'Europe/Paris', '$boss', '{"whatsappIntegration": true}', '$(link 1)');
insert into public.members (workspace_id, user_id, is_owner, is_admin, status)
select '$ws', x, x = '$boss', x = '$boss', 'active' from unnest(array['$boss', '$ada', '$bob', '$cid']::uuid[]) x;
SQL
group=$(q "select id from public.workspace_whatsapp_groups where workspace_id = '$ws' and older_apps")

# report PERSON VERSION, replace FROM TO, settings ADDRESS LINK, column LINK: the last two are the old ways of writing the link
report() { echo "$(as "$1") select public.whatsapp_group_mark_v1('$ws', '$group', gen_random_uuid(), 'broken', true, $2)::text;"; }
replace() { echo "$(as "$boss") select public.whatsapp_group_save_v1('$ws', '$group', gen_random_uuid(), '{\"link\":\"$(link "$1")\"}', '{\"link\":\"$(link "$2")\"}')::text;"; }
settings() { echo "$(as "$boss") select 'the settings are ' || (public.save_workspace_settings('$ws', null, '{\"address\":\"$1\",\"whatsapp_group\":\"$(link "$2")\"}') ->> 'status');"; }
column() { echo "$(as "$boss") update public.workspaces set whatsapp_group = '$(link "$1")' where id = '$ws' returning 'the column is ' || whatsapp_group;"; }
version() { q "select link_version from public.workspace_whatsapp_groups where id = '$group'"; }
# notices CONDITION: how many notices there are about the group
notices() { q "select count(*) from public.events where type = 'whatsapp_link_broken' and payload ->> 'group' = '$group' and $1"; }
# holds N: the column of the business and the marked group both hold the link N
holds() {
  expect "the column and its group" \
    "$(q "select w.whatsapp_group || ' ' || g.link from public.workspaces w join public.workspace_whatsapp_groups g on g.workspace_id = w.id and g.older_apps where w.id = '$ws'")" \
    "$(link "$1") $(link "$1")"
}

wait_marker() {
  local i=0
  while (( i < 100 )); do [[ -e "$1" ]] && return 0; sleep 0.1; ((i+=1)); done
  echo "::error::holder did not take its lock" >&2; return 1
}
wait_lock() {
  local i=0 result
  while (( i < 100 )); do
    result=$(q "select count(*) from pg_stat_activity where application_name = '$1' and wait_event_type = 'Lock'")
    [[ "$result" != 0 ]] && return 0
    sleep 0.1; ((i+=1))
  done
  echo "::error::contender did not wait on a lock: $1" >&2; return 1
}
# race NAME HOLDER CONTENDER WANT: the first keeps its transaction open until the second waits for it, twenty seconds at most.
# WANT is what the second says at its end: a part of its answer, or of its refusal.
race() {
  local name=$1 holder contender
  rm -f "$scratch/ready" "$scratch/go"
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$name.a" 2>&1 <<SQL &
begin;
$2
\! touch '$scratch/ready'
\! i=0; while [ ! -e '$scratch/go' ] && [ \$i -lt 200 ]; do sleep 0.1; i=\$((i+1)); done
commit;
SQL
  holder=$!
  wait_marker "$scratch/ready" || { cat "$scratch/$name.a" >&2; exit 1; }
  PGAPPNAME="whatsapp-race-$name" psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose >"$scratch/$name.b" 2>&1 <<SQL &
begin;
$3
commit;
SQL
  contender=$!
  wait_lock "whatsapp-race-$name" || { cat "$scratch/$name.b" >&2; exit 1; }
  touch "$scratch/go"
  wait "$holder" || { echo "::error::$name: the first failed" >&2; cat "$scratch/$name.a" >&2; exit 1; }
  wait "$contender" || true
  grep -qF -- "$4" "$scratch/$name.b" || { echo "::error::$name: the second did not say $4" >&2; cat "$scratch/$name.b" >&2; exit 1; }
}


psql "$url" -X -qAt -v ON_ERROR_STOP=1 >/dev/null <<SQL
begin;
$(report "$ada" 1)
commit;
SQL
expect "one report tells nobody" "$(notices true)" 0
race third "$(report "$bob" 1)" "$(report "$cid" 1)" '"broken": true'
expect "two reports at one moment make one notice" "$(notices true) $(notices "not (payload ? 'ended')")" "1 1"
echo "the second and the third report: the third waited and there is one notice"

race late "$(replace 1 2)" "$(report "$boss" 1)" '"counted": false'
expect "no notice is open for the new link" "$(notices true) $(notices "not (payload ? 'ended')")" "1 0"
race replaced "$(report "$boss" "$(version)")" "$(replace 2 3)" '"became_restricted": false'
expect "the notice of the old link has ended" "$(notices true) $(notices "not (payload ? 'ended')")" "2 0"
echo "a report and a new link: the second waited, and no notice is open"

race page_first "$(settings one 3)" "$(replace 3 4)" '"became_restricted": false'
holds 4
race link_first "$(replace 4 5)" "$(settings two 4)" 'the settings are saved'
holds 5
expect "the old page saved its other setting" "$(q "select address from public.workspaces where id = '$ws'")" two
race column_first "$(column 5)" "$(replace 5 6)" '"became_restricted": false'
holds 6
race link_before_column "$(replace 6 7)" "$(column 6)" "the column is $(link 7)"
holds 7
race both_new "$(settings three 8)" "$(replace 7 9)" changed_meanwhile
holds 8
echo "an old page and a new link: the second waited, and the column holds the link of its group"
