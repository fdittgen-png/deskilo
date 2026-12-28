-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (my_whatsapp_groups_v1 answers one key more, which an app of the last release does not read; it calls none of the new functions)
--
-- A conversation goes on in a WhatsApp group, and whoever manages the groups is told who is to be taken out of one.
--
--   * conversation_whatsapp_groups ties a group conversation to one WhatsApp group. Whoever administers the conversation and manages the
--     groups, or is given that group, ties it; who the group is not meant for learns of no tie.
--   * my_whatsapp_groups_v1 says of a group for an activity, a class, a course or a site which one it is; of roles it says nothing.
--   * whatsapp_groups_take_out_v1 reads from the marks "I am in" who is no longer meant for a group. DesKilo does not know who is in the
--     group in WhatsApp. The entry ends when it is said to be done, with the mark, the group or a right that comes back.

-- ── for whom, now and lately ────────────────────────────────────────────────────────────────────────────────

create or replace function public.whatsapp_group_is_for_since(p_group public.workspace_whatsapp_groups, p_member public.members, p_since timestamptz)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
select coalesce(p_member.workspace_id = p_group.workspace_id and p_member.status = 'active' and p_member.user_id is not null, false)
     and case p_group.audience
    when 'everybody' then true
    when 'roles' then
         ('owner' = any (p_group.base_roles) and p_member.is_owner)
      or ('co_owner' = any (p_group.base_roles) and p_member.co_owner = 'active')
      or ('admin' = any (p_group.base_roles) and p_member.is_admin)
      or ('member' = any (p_group.base_roles) and not p_member.is_owner and p_member.co_owner is distinct from 'active' and not p_member.is_admin)
      or (public.feature_effective(p_group.workspace_id, 'customRoles') and exists (
            select 1 from public.workspace_whatsapp_group_roles gr
              join public.workspace_roles r on r.id = gr.role_id and r.active
              join public.workspace_role_members rm on rm.role_id = r.id and rm.member_id = p_member.id
             where gr.group_id = p_group.id))
    when 'site' then coalesce(p_member.home_site_id = p_group.site_id, false)
    else exists (
      select 1 from public.sessions s join public.services v on v.id = s.service_id
        -- a date, a place or an enrolment that was given up after p_since still counts: its row was changed then
        cross join lateral (select p_since < now() as looks_back) l
       where s.workspace_id = p_group.workspace_id and s.ends_at > p_since
         and (s.state in ('draft', 'scheduled', 'completed') or (l.looks_back and s.modified_datetime > p_since))
         and case p_group.audience when 'class' then s.service_id = p_group.service_id
                                   when 'course' then s.course_series_id = p_group.course_series_id
                                   else v.category_id = p_group.category_id end
         and (public.session_leads(s.id, p_member.id)
              -- a place, not a wish for one: neither the waiting list, nor an offered or unpaid place, nor a cancelled one
              or exists (select 1 from public.session_bookings b where b.session_id = s.id and b.member_id = p_member.id
                            and (b.state in ('booked', 'attended', 'no_show') or (l.looks_back and b.modified_datetime > p_since)))
              or exists (select 1 from public.session_enrolments e where e.course_series_id = s.course_series_id and e.member_id = p_member.id
                            and (e.state = 'active' or (l.looks_back and e.modified_datetime > p_since))))) end
$function$;
revoke execute on function public.whatsapp_group_is_for_since(public.workspace_whatsapp_groups, public.members, timestamptz) from public, anon, authenticated;
comment on function public.whatsapp_group_is_for_since(public.workspace_whatsapp_groups, public.members, timestamptz) is 'Whether a WhatsApp group is for a person now, or, of an activity, a class or a course, was at some time since the one given.';

-- restates 1468: the rule stands in whatsapp_group_is_for_since; the answer is the same
create or replace function public.whatsapp_group_is_for(p_group public.workspace_whatsapp_groups, p_member public.members)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
select public.whatsapp_group_is_for_since(p_group, p_member, now())
$function$;
revoke execute on function public.whatsapp_group_is_for(public.workspace_whatsapp_groups, public.members) from public, anon, authenticated;

-- restates 1468: with what a group is for, so that the page of a class, a course or an activity finds its own
create or replace function public.my_whatsapp_groups_v1(p_workspace_id uuid)
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'name', g.name, 'purpose', g.purpose, 'link', g.link, 'link_version', g.link_version,
           'open_to_everybody', g.audience = 'everybody',
           'for', case when g.audience in ('activity', 'class', 'course', 'site') then
             jsonb_build_object('kind', g.audience, 'id', coalesce(g.category_id, g.service_id, g.course_series_id, g.site_id)) end,
           'joined', k.joined_at is not null, 'broken', coalesce(k.broken_version = g.link_version, false)) order by g.sort_order, g.name, g.id), '[]'::jsonb)
    from public.whatsapp_group_mine(p_workspace_id) g
    left join (public.workspace_whatsapp_group_marks k join public.members m on m.id = k.member_id and m.user_id = auth.uid()) on k.group_id = g.id
$function$;
revoke execute on function public.my_whatsapp_groups_v1(uuid) from public, anon;
grant execute on function public.my_whatsapp_groups_v1(uuid) to authenticated;

-- ── who manages the groups ──────────────────────────────────────────────────────────────────────────────────

create or replace function public.whatsapp_groups_managed(p_workspace_id uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
select not public.mcp_is_delegated()
   and coalesce(public.is_owner_of(p_workspace_id) or public.has_permission(p_workspace_id, 'workspaceSettings')
                or public.has_permission(p_workspace_id, 'manageIntegrations'), false)
$function$;
revoke execute on function public.whatsapp_groups_managed(uuid) from public, anon, authenticated;
comment on function public.whatsapp_groups_managed(uuid) is 'Whether the caller manages the WhatsApp groups of a business: the owners, and whoever has the settings or the integrations.';

-- restates 1468: who manages is asked of whatsapp_groups_managed; the refusals are the same
create or replace function public.whatsapp_groups_guard(p_workspace_id uuid)
 returns void
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
begin
  if not public.whatsapp_groups_managed(p_workspace_id) then
    raise exception 'not allowed to manage the WhatsApp groups' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'whatsappIntegration') then
    raise exception 'the WhatsApp groups are off' using errcode = 'DKN01';
  end if;
end;
$function$;
revoke execute on function public.whatsapp_groups_guard(uuid) from public, anon, authenticated;

-- ── a conversation and its group ────────────────────────────────────────────────────────────────────────────

do $keys$
begin
  if not exists (select 1 from pg_constraint where conrelid = 'public.conversations'::regclass and conname = 'conversations_workspace_id_id_key') then
    alter table public.conversations add constraint conversations_workspace_id_id_key unique (workspace_id, id);
  end if;
end
$keys$;

create table public.conversation_whatsapp_groups (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  conversation_id uuid not null unique,
  group_id uuid not null,
  unique (workspace_id, id),
  foreign key (workspace_id, conversation_id) references public.conversations (workspace_id, id) on delete cascade,
  foreign key (workspace_id, group_id) references public.workspace_whatsapp_groups (workspace_id, id) on delete cascade
);
create index conversation_whatsapp_groups_group on public.conversation_whatsapp_groups (group_id);
select public.ensure_system_columns('conversation_whatsapp_groups');
select public.ensure_table_guards('public.conversation_whatsapp_groups', array['workspaceSettings']);
revoke select on public.conversation_whatsapp_groups from authenticated;
comment on table public.conversation_whatsapp_groups is 'The WhatsApp group a group conversation goes on in. Read through functions only: who the group is not meant for learns of no tie.';

create or replace function public.conversation_whatsapp_group_v1(p_conversation uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare
  v_talk public.conversations;
  v_tied public.workspace_whatsapp_groups;
  v_mine uuid[];
  v_manages boolean;
  v_choices jsonb := '[]'::jsonb;
  v_ties boolean := false;
begin
  perform public.mcp_require_native();
  select c.* into v_talk from public.conversations c
    join public.conversation_participants p on p.conversation_id = c.id and p.left_at is null
    join public.members m on m.id = p.member_id and m.user_id = auth.uid() and m.status = 'active'
   where c.id = p_conversation and c.kind = 'group';
  if v_talk.id is null or not public.feature_effective(v_talk.workspace_id, 'whatsappIntegration') then
    return jsonb_build_object('group', null, 'may_tie', false, 'tied', null, 'choices', '[]'::jsonb);
  end if;
  select g.* into v_tied from public.conversation_whatsapp_groups t join public.workspace_whatsapp_groups g on g.id = t.group_id
   where t.conversation_id = v_talk.id;
  v_mine := array(select g.id from public.whatsapp_group_mine(v_talk.workspace_id) g);
  if public.is_conversation_admin(v_talk.id) then
    v_manages := public.whatsapp_groups_managed(v_talk.workspace_id);
    select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'name', g.name) order by g.sort_order, g.name, g.id), '[]'::jsonb) into v_choices
      from public.workspace_whatsapp_groups g
     where g.workspace_id = v_talk.workspace_id and g.in_use and g.link <> '' and (v_manages or g.id = any (v_mine));
    -- tied to a group this person is not given: nothing to choose, as for somebody who has no group to choose from
    v_ties := case when v_tied.id is null then v_choices <> '[]'::jsonb else v_manages or v_tied.id = any (v_mine) end;
  end if;
  return jsonb_build_object(
    'group', case when v_tied.id = any (v_mine) then jsonb_build_object('id', v_tied.id, 'name', v_tied.name) end,
    'may_tie', v_ties,
    'tied', case when v_ties and v_tied.id is not null then jsonb_build_object('id', v_tied.id, 'name', v_tied.name, 'in_use', v_tied.in_use) end,
    'choices', case when v_ties then v_choices else '[]'::jsonb end);
end;
$function$;
revoke execute on function public.conversation_whatsapp_group_v1(uuid) from public, anon;
grant execute on function public.conversation_whatsapp_group_v1(uuid) to authenticated;
comment on function public.conversation_whatsapp_group_v1(uuid) is 'The WhatsApp group a conversation goes on in, for those it is meant for, and what its administrator can choose; the same empty answer for everybody else. No link.';

create or replace function public.conversation_whatsapp_group_set_v1(p_conversation uuid, p_group_id uuid, p_seen uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_now jsonb;
begin
  perform public.mcp_require_native();
  -- two administrators at once: the second one sees what the first one chose
  perform 1 from public.conversations c where c.id = p_conversation for update;
  v_now := public.conversation_whatsapp_group_v1(p_conversation);
  if not (v_now ->> 'may_tie')::boolean
     or (p_group_id is not null and not (v_now -> 'choices') @> jsonb_build_array(jsonb_build_object('id', p_group_id))) then
    raise exception 'there is no such group for this conversation' using errcode = 'DKN01', detail = 'whatsapp_group_unknown';
  end if;
  if (v_now #>> '{tied,id}')::uuid is distinct from p_seen then
    raise exception 'the WhatsApp group of the conversation changed meanwhile' using errcode = 'DK409', detail = '{"reason": "changed_meanwhile"}';
  end if;
  if p_group_id is null then
    delete from public.conversation_whatsapp_groups t where t.conversation_id = p_conversation;
  else
    insert into public.conversation_whatsapp_groups (workspace_id, conversation_id, group_id)
    select c.workspace_id, c.id, p_group_id from public.conversations c where c.id = p_conversation
    on conflict (conversation_id) do update set group_id = excluded.group_id;
  end if;
end;
$function$;
revoke execute on function public.conversation_whatsapp_group_set_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.conversation_whatsapp_group_set_v1(uuid, uuid, uuid) to authenticated;
comment on function public.conversation_whatsapp_group_set_v1(uuid, uuid, uuid) is 'Ties a group conversation to a WhatsApp group in use, or to none, when it is still tied as the page showed.';

-- ── who is to be taken out ──────────────────────────────────────────────────────────────────────────────────

alter table public.workspace_whatsapp_group_marks add column left_at timestamptz;
revoke select (left_at) on public.workspace_whatsapp_group_marks from authenticated, anon;
comment on column public.workspace_whatsapp_group_marks.left_at is 'When the person left the business; a mark of somebody who left is kept for 90 days, for the one who takes them out of the group.';

create or replace function public.whatsapp_group_marks_leave()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if new.status = 'exited' then
    -- what they said of a link is of no use any more
    delete from public.workspace_whatsapp_group_marks k where k.member_id = new.id and k.joined_at is null;
    update public.workspace_whatsapp_group_marks k set left_at = now(), broken_version = null where k.member_id = new.id;
  else
    update public.workspace_whatsapp_group_marks k set left_at = null where k.member_id = new.id and k.left_at is not null;
  end if;
  return null;
end;
$function$;
revoke execute on function public.whatsapp_group_marks_leave() from public, anon, authenticated;
comment on function public.whatsapp_group_marks_leave() is 'Notes on the marks "I am in" that the person left the business, and takes the note back when they return.';
create trigger members_whatsapp_group_marks after update of status on public.members
  for each row when (old.status is distinct from new.status) execute function public.whatsapp_group_marks_leave();
-- BEGIN UPGRADE 1477_whatsapp_group_conversations.sql
update public.workspace_whatsapp_group_marks k set left_at = now(), broken_version = null
  from public.members m where m.id = k.member_id and m.status = 'exited' and k.left_at is null;
-- END UPGRADE

create or replace function public.whatsapp_group_marks_purge()
 returns integer
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_gone int;
begin
  delete from public.workspace_whatsapp_group_marks k where k.left_at <= now() - make_interval(days => 90);
  get diagnostics v_gone = row_count;
  return v_gone;
end;
$function$;
revoke execute on function public.whatsapp_group_marks_purge() from public, anon, authenticated;
comment on function public.whatsapp_group_marks_purge() is 'Deletes what is kept of people who left a business 90 days ago and had said that they are in a WhatsApp group.';
do $cron$
begin
  create extension if not exists pg_cron;
  perform cron.unschedule('deskilo-whatsapp-group-marks')
    where exists (select 1 from cron.job where jobname = 'deskilo-whatsapp-group-marks');
  perform cron.schedule('deskilo-whatsapp-group-marks', '35 4 * * *', $job$select public.whatsapp_group_marks_purge()$job$);
exception when others then
  raise notice 'pg_cron unavailable (%): an operator runs whatsapp_group_marks_purge() once a day instead', sqlerrm;
end
$cron$;

create or replace function public.whatsapp_group_to_take_out(p_workspace_id uuid)
 returns setof public.workspace_whatsapp_group_marks
 language sql
 stable security definer
 set search_path to 'public'
as $function$
select k.* from public.workspace_whatsapp_group_marks k
    join public.workspace_whatsapp_groups g on g.id = k.group_id
    join public.members m on m.id = k.member_id
    -- who books week by week is in no class between two bookings
    cross join lateral (select g.audience in ('activity', 'class', 'course') as by_dates, now() - make_interval(days => 14) as lately) l
   where k.workspace_id = p_workspace_id and k.joined_at is not null
     and case m.status
       when 'exited' then k.left_at > now() - make_interval(days => 90)
       when 'active' then
         m.user_id is not null
         -- what the group was for is deleted: it is for nobody until somebody says for whom, and nobody is to be taken out for that
         and (g.audience in ('everybody', 'roles') or coalesce(g.category_id, g.service_id, g.course_series_id, g.site_id) is not null)
         and not public.whatsapp_group_is_for_since(g, m, case when l.by_dates then l.lately else now() end)
         and (not l.by_dates or coalesce((g.value_changes #>> '{audience,at}')::timestamptz, '-infinity') <= l.lately)
       else false end
$function$;
revoke execute on function public.whatsapp_group_to_take_out(uuid) from public, anon, authenticated;
comment on function public.whatsapp_group_to_take_out(uuid) is 'The marks "I am in" of people a WhatsApp group is no longer for; of an activity, a class or a course only once that has been so for 14 days.';

create or replace function public.whatsapp_groups_take_out_v1(p_workspace_id uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
begin
  perform public.whatsapp_groups_guard(p_workspace_id);
  return (select coalesce(jsonb_agg(jsonb_build_object('id', k.id, 'member_id', k.member_id, 'group', g.name, 'left', m.status = 'exited',
            -- the class, the course or the activity the person has no place in any more; empty when they left or the group is for others
            'place', case when m.status = 'active' then coalesce(
              (select v.name from public.services v where v.id = g.service_id),
              (select c.title from public.session_course_series c where c.id = g.course_series_id),
              (select a.label from public.service_categories a where a.id = g.category_id)) end) order by g.sort_order, g.name, k.id), '[]'::jsonb)
            from public.whatsapp_group_to_take_out(p_workspace_id) k
            join public.workspace_whatsapp_groups g on g.id = k.group_id
            join public.members m on m.id = k.member_id);
end;
$function$;
revoke execute on function public.whatsapp_groups_take_out_v1(uuid) from public, anon;
grant execute on function public.whatsapp_groups_take_out_v1(uuid) to authenticated;
comment on function public.whatsapp_groups_take_out_v1(uuid) is 'For whoever manages the WhatsApp groups: who said "I am in" and is no longer meant for the group. No link, and the person by their record only.';

create or replace function public.whatsapp_group_taken_out_v1(p_workspace_id uuid, p_mark_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_mark public.workspace_whatsapp_group_marks;
begin
  perform public.whatsapp_groups_guard(p_workspace_id);
  perform 1 from public.workspace_whatsapp_group_marks k where k.id = p_mark_id and k.workspace_id = p_workspace_id for update;
  -- an entry that is gone by now is what was asked for; a mark that stands for somebody the group is for again is left alone
  select * into v_mark from public.whatsapp_group_to_take_out(p_workspace_id) k where k.id = p_mark_id;
  if v_mark.left_at is not null then
    delete from public.workspace_whatsapp_group_marks k where k.id = v_mark.id;
  else
    update public.workspace_whatsapp_group_marks k set joined_at = null where k.id = v_mark.id;
  end if;
end;
$function$;
revoke execute on function public.whatsapp_group_taken_out_v1(uuid, uuid) from public, anon;
grant execute on function public.whatsapp_group_taken_out_v1(uuid, uuid) to authenticated;
comment on function public.whatsapp_group_taken_out_v1(uuid, uuid) is 'Says that somebody was taken out of a WhatsApp group: their mark "I am in" ends with it.';

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('conversation_whatsapp_groups', 'workspaceSettings');
-- END EXPORT TABLE ROWS

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1477);
