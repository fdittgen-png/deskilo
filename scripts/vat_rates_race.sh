#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Two people save the VAT rates of a business at the same moment. The holder changes the percentage of the one rate by its
# row and keeps its transaction open; the contender adds the rate as it was called before, without a row, and WAITS. Then the
# changed row is no longer the rate the contender named: that one is a row of its own, the default, with its own percentage,
# and the changed one is switched off. A holder that never took its lock, or a contender that never waited, fails the
# script. Fresh ids per run; the cleanup removes the business.
set -euo pipefail
url=${1:?usage: vat_rates_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
owner=$(uid)
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  psql "$url" -X -q -v ON_ERROR_STOP=1 >/dev/null 2>&1 <<SQL ||
begin;
alter table public.members disable trigger user;
delete from public.members where workspace_id in (select id from public.workspaces where created_by = '$owner');
alter table public.members enable trigger user;
delete from public.workspaces where created_by = '$owner';
commit;
SQL
    echo "::warning::VAT rates race fixture cleanup failed" >&2
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
as_owner="select set_config('request.jwt.claims', '{\"sub\":\"$owner\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"
ws=$(psql "$url" -X -qAt -v ON_ERROR_STOP=1 <<SQL | tail -1
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('$owner', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$owner@vat-race.test', '', now(), now(), now());
begin;
$as_owner
select public.create_workspace('VAT race', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null) as ws \gset
reset role;
commit;
update public.workspaces set feature_flags = coalesce(feature_flags, '{}'::jsonb) || '{"vatManagement": true}' where id = :'ws';
\echo :ws
SQL
)
[[ "$ws" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::fixture incomplete: '$ws'" >&2; exit 1; }
# save PERCENT [ROW]: the one rate of the business, its default, with the percentage; of the row where one is named
save() {
  echo "$as_owner select 'saved' || public.set_vat_rates('$ws', jsonb_build_array(jsonb_build_object('id', '${2:-}', 'label', 'Standard', 'percent', $1, 'is_default', true)))::text;"
}
# until_done MESSAGE COMMAND...: waits for the command to succeed, and fails the script when it never does
until_done() {
  local name=$1 i=0
  shift
  while (( i < 100 )); do "$@" && return 0; sleep 0.1; ((i+=1)); done
  echo "::error::$name" >&2
  return 1
}
waits() { [[ $(q "select count(*) from pg_stat_activity where application_name = 'vat-rates-race' and wait_event_type = 'Lock'") != 0 ]]; }

q "begin; $(save 20) commit;" >/dev/null
row=$(q "select id from public.vat_rates where workspace_id = '$ws'")
psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/holder" 2>&1 <<SQL &
begin;
$(save 21 "$row")
reset role;
\! touch '$scratch/ready'
select pg_sleep(3);
commit;
SQL
holder=$!
until_done 'the holder did not take its lock' test -e "$scratch/ready"
PGAPPNAME=vat-rates-race psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/contender" 2>&1 <<SQL &
begin;
$(save 20)
commit;
SQL
contender=$!
until_done 'the contender did not wait on a lock' waits
wait "$holder" || { echo "::error::the first save failed" >&2; cat "$scratch/holder" >&2; exit 1; }
wait "$contender" || { echo "::error::the second save failed" >&2; cat "$scratch/contender" >&2; exit 1; }
expect "each rate keeps the percentage it was saved with, and the last one saved is the default" \
  "$(q "select string_agg(trim_scale(percent) || case when active then '' else ' off' end || case when is_default then '*' else '' end, ', ' order by percent) from public.vat_rates where workspace_id = '$ws'")" \
  "20*, 21 off"
echo "VAT rates race: ok"
