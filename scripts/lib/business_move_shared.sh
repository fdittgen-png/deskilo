# shellcheck shell=bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# What the two checks of scripts/business_move.py share: business_move_check.sh and business_move_in_check.sh source it.
# ${check} is the name each says in front of a failure.

# sql DATABASE TEXT: what the text answers.
sql() { psql "$1" -X -qAt -v ON_ERROR_STOP=1 <<< "$2"; }
fail() { echo "::error::${check:?}: $*" >&2; exit 1; }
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
# take_away DATABASE: removes what a check puts there. Its posted records refuse a delete, so for this one transaction no
# trigger runs; only on a disposable copy.
take_away() {
  sql "$1" "begin;
set local session_replication_role = replica;
do \$\$
declare
  gone uuid[] := array(select id from public.workspaces where name in ('Restore A', 'Restore B', 'Move elsewhere'));
  members uuid[] := array(select id from public.members where workspace_id = any(gone));
  people uuid[] := array(select id from auth.users where email in ('restore-a@deskilo.test', 'restore-b@deskilo.test') or email like 'move-%@deskilo.test');
  t record;
begin
  for t in select c.relname as name, bool_or(a.attname = 'workspace_id') as its_own from pg_class c join pg_attribute a on a.attrelid = c.oid
            where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and a.attname in ('workspace_id', 'member_id') and not a.attisdropped
            group by c.relname loop
    if t.its_own then execute format('delete from public.%I where workspace_id = any(\$1)', t.name) using gone;
    else execute format('delete from public.%I where member_id = any(\$1)', t.name) using members; end if;
  end loop;
  delete from storage.objects where split_part(name, '/', 1) = any(gone::text[]);
  delete from public.organisations where head_workspace_id = any(gone);
  delete from public.workspaces where id = any(gone);
  delete from public.profiles where id = any(people);
  delete from auth.users where id = any(people);
end \$\$;
delete from vault.secrets where name = 'business_move_check';
commit;" > /dev/null
}
# sign_up DATABASE ID NAME: a confirmed sign-in.
sign_up() {
  sql "$1" "insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('$2', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$3@deskilo.test', '', now(), now(), now());
insert into public.profiles (id) values ('$2') on conflict do nothing;" > /dev/null
}
