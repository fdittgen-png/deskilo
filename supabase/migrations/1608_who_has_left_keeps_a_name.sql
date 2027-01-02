-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release skips the purpose 'name' and the two new keys, and shows the new entry as a plain one)
--
-- Who has left a business keeps a name there for those who manage its members, until the membership is erased: the list, the
-- calendar and the alerts go on saying who it was. Leaving writes one entry for them, with the number of bookings still ahead;
-- the bookings stay until somebody frees them. A projection says 'never_seen' only where it is known, and the export of one's
-- own data holds the address one signs in with.

create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text) returns text language plpgsql as $fn$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end
$fn$;
revoke execute on function pg_temp.place_replace(text, text, text) from public, anon;

-- ── 1. the name of who has left ─────────────────────────────────────────────────────────────────────────────────────
do $patch$
declare
  v_def text;
  v_caller text;
begin
  -- the last way out before the purposes of a member: nobody active or paused here
  v_def := pg_temp.place_replace(pg_get_functiondef('public.member_profile_purposes(uuid, uuid)'::regprocedure),
    $p$(and\s+m\.status\s+in\s+\('active',\s*'paused'\)\)\s+then)(\s+return\s+v_purposes;\s+end\s+if;\s+v_purposes\s*:=\s*array\['community'\];)$p$,
    $n$\1
    -- who has left and was not erased keeps a name, and only that, for whoever manages the members
    if exists (select 1 from public.members m
                where m.workspace_id = p_workspace and m.user_id = p_subject
                  and m.status = 'exited')
       -- after an erasure no name is read, also in the twin of the business
       and not exists (select 1 from public.members m
                        where m.user_id = p_subject and m.workspace_id in (p_workspace, public.workspace_twin_id(p_workspace))
                          and public.member_profile_closed(m.id))
       and public.has_permission(p_workspace, 'manageMembers') then
      return array['name'];
    end if;\2$n$);
  if v_def is null then raise exception 'member_profile_purposes is not as expected' using errcode = 'DKN02'; end if;
  execute v_def;

  v_def := pg_temp.place_replace(pg_get_functiondef('public.member_profile_projection(uuid, text[], uuid)'::regprocedure),
    $p$then\s+pr\.last_seen_at\s+end\)\)\s+else\s+'\{\}'::jsonb\s+end$p$,
    $n$then pr.last_seen_at end)
           -- said only where it is known: the presence may be read, and the account never signed in
           || case when pr.last_seen_at is null and public.community_field_shown(p.id, 'presence', p_viewer)
                    and exists (select 1 from auth.users u where u.id = p.id and u.last_sign_in_at is null)
                   then jsonb_build_object('never_seen', true) else '{}'::jsonb end) else '{}'::jsonb end
    || case when 'name' = any(p_purposes) then jsonb_build_object('name',
         jsonb_build_object('display_name', coalesce(p.display_name, ''))) else '{}'::jsonb end$n$);
  if v_def is null then raise exception 'member_profile_projection is not as expected' using errcode = 'DKN02'; end if;
  execute v_def;

  -- who changed a value is named for the same readers as before: a name alone is no answer there
  foreach v_caller in array array[
    'public.moved_values_refuse(uuid, text[], jsonb, jsonb, jsonb, jsonb, jsonb, jsonb)',
    (select p.oid::regprocedure::text from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'save_service_v1')] loop
    v_def := pg_temp.place_replace(pg_get_functiondef(v_caller::regprocedure),
      $p$cardinality\s*\(\s*(public\.member_profile_purposes\s*\(p_workspace_id,\s*\([^)]*\)::uuid\))\s*\)\s*>\s*0$p$,
      $n$'community' = any (\1)$n$);
    if v_def is null then raise exception '% is not as expected', v_caller using errcode = 'DKN02'; end if;
    execute v_def;
  end loop;

  v_def := pg_temp.place_replace(pg_get_functiondef('public.export_my_personal_data_v1()'::regprocedure),
    $p$(from\s+public\.profile_birthdays\s+b\s+where\s+b\.user_id\s*=\s*v_me\)\))(\s+from\s+public\.profiles\s+p\s+where\s+p\.id\s*=\s*v_me\),)$p$,
    $n$\1
      || jsonb_build_object('sign_in_email', (select u.email from auth.users u where u.id = v_me))\2$n$);
  if v_def is null then raise exception 'export_my_personal_data_v1 is not as expected' using errcode = 'DKN02'; end if;
  execute v_def;

  -- the entry is for who manages the members, also not for the person themselves when they come back
  v_def := pg_temp.place_replace(pg_get_functiondef('public.event_type_restriction(text)'::regprocedure),
    $p$(when\s+'privacy_incident'\s+then\s+'managePrivacy')$p$, $n$\1
    when 'member_left' then 'manageMembers'$n$);
  if v_def is null then raise exception 'event_type_restriction is not as expected' using errcode = 'DKN02'; end if;
  execute v_def;
end
$patch$;

-- The caller's own membership that can be erased: the one they have, or the one they have left, until it is erased. Who has left
-- can still erase what is kept of them.
create or replace function public.my_erasable_member(p_workspace_id uuid)
returns public.members language plpgsql stable security definer set search_path = public as $fn$
declare
  v_member public.members;
begin
  select * into v_member from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
     and (m.status in ('active', 'paused') or m.status = 'exited' and not public.member_erased(m.id));
  if v_member.id is null then
    raise exception 'not a member of this workspace' using errcode = 'DKK28';
  end if;
  return v_member;
end;
$fn$;
revoke execute on function public.my_erasable_member(uuid) from public, anon, authenticated;

-- The rule whether members may erase for themselves is read here as the server reads it: who has left is no member any more.
do $patch$
declare
  v_def text := pg_temp.place_replace(pg_get_functiondef('public.erase_my_membership(uuid)'::regprocedure),
    $p$public\.setting_value\(\s*p_workspace_id,\s*'privacy\.member_self_service'\s*\)$p$,
    'public.setting_value_core(p_workspace_id, ''privacy.member_self_service'')');
begin
  if v_def is null then raise exception 'erase_my_membership is not as expected' using errcode = 'DKN02'; end if;
  execute v_def;
end
$patch$;

-- ── 2. the entry that somebody left ─────────────────────────────────────────────────────────────────────────────────
do $types$
declare
  r record;
  v_def text;
begin
  for r in select * from (values
    ('events', 'events_type_check', 'type'),
    ('validation_policies', 'validation_policies_event_type_check', 'event_type')
  ) as c(table_name, constraint_name, column_name) loop
    select pg_get_constraintdef(oid) into v_def from pg_constraint
     where conrelid = ('public.' || r.table_name)::regclass and conname = r.constraint_name;
    if v_def is null or position('CHECK (' in v_def) <> 1 then
      raise exception 'the event type constraint % is not there', r.constraint_name using errcode = 'P0001';
    end if;
    if position(quote_literal('member_left') in v_def) = 0 then
      execute format('alter table public.%I drop constraint %I', r.table_name, r.constraint_name);
      execute format('alter table public.%I add constraint %I ', r.table_name, r.constraint_name)
        || replace(v_def, 'CHECK (', format('CHECK (%I = %L OR ', r.column_name, 'member_left'));
    end if;
  end loop;
end
$types$;
-- BEGIN EVENT TYPE ROWS (one row per event type; a new type is one more row)
insert into public.event_type_entries (event_type, waits_for_decision, view_permissions) values
('member_left', false, '{manageMembers}')
on conflict (event_type) do update
  set waits_for_decision = excluded.waits_for_decision, view_permissions = excluded.view_permissions;
-- END EVENT TYPE ROWS

-- Ends the caller's own membership. Whoever was a member is told of to those who manage the members, once, with the number of
-- bookings still ahead; whoever only waited for an answer leaves no entry.
-- restates 0001
create or replace function public.leave_workspace(p_workspace_id uuid)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_was public.members;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = 'DKN01'; end if;
  -- a stranger, or who left before, changes nothing here and is told nothing; the lock lets a second press find the first
  select m.* into v_was from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status <> 'exited' for update;
  if not found then return; end if;
  perform public.rest_lets_person(p_workspace_id);
  update public.members set status = 'exited'
  where workspace_id = p_workspace_id and user_id = auth.uid();
  if v_was.status in ('active', 'paused') then
    perform public.record_applied_event(p_workspace_id, 'member_left', v_was.id, v_was.id,
      jsonb_build_object('bookings', (select count(*) from public.reservations r
         where r.workspace_id = p_workspace_id and r.member_id = v_was.id and r.status = 'reserved'
           and r.starts_at > public.business_now(p_workspace_id))));
  end if;
  perform set_config('deskilo.rest_lets', '', true);
end;
$fn$;
revoke execute on function public.leave_workspace(uuid) from public, anon;

select public.set_deskilo_schema_version(1608);
