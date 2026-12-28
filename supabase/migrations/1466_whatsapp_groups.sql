-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (workspaces.whatsapp_group stays: an app of the last release reads and writes the link of the group marked for it there)
--
-- A business has several WhatsApp groups, each for the people it is for.
--
--   * workspace_whatsapp_groups holds them. A link leaves the table only through the functions below, each of which checks who asks.
--   * One group at most is the one older apps see. workspaces.whatsapp_group follows it while it is in use and for everybody, and is
--     empty otherwise; no other group takes its place.
--   * What an older app writes into that column changes the link of that group and nothing else. A link that was replaced there is
--     remembered, so a page that still holds it does not bring it back.
--   * A person marks for themselves "I am in" and "the link does not work". The second counts for the link it was said of.

-- ── the link ────────────────────────────────────────────────────────────────────────────────────────────────
create or replace function public.whatsapp_link_ok(p_link text)
 returns boolean
 language sql
 immutable
 set search_path to 'public'
as $function$
-- after the code WhatsApp itself appends how the link was shared: mode, or s, p and ilr
  select coalesce(p_link ~ '^https://chat\.whatsapp\.com/(invite/)?[A-Za-z0-9_-]{4,64}/?(\?(mode|s|p|ilr)=[A-Za-z0-9_]{1,40}(&(mode|s|p|ilr)=[A-Za-z0-9_]{1,40})*)?$', false)
$function$;
revoke execute on function public.whatsapp_link_ok(text) from public, anon, authenticated;
comment on function public.whatsapp_link_ok(text) is 'Whether a text is an invitation into a WhatsApp group: the address, a code, and nothing after it than what WhatsApp appends.';

create or replace function public.whatsapp_link_code(p_link text)
 returns text
 language sql
 immutable
 set search_path to 'public'
as $function$
-- a link kept from before the full check may hold no code: it is then compared as it stands
  select coalesce(case when public.whatsapp_link_ok(p_link) then substring(p_link from '^https://chat\.whatsapp\.com/(?:invite/)?([A-Za-z0-9_-]+)') end, p_link)
$function$;
revoke execute on function public.whatsapp_link_code(text) from public, anon, authenticated;
comment on function public.whatsapp_link_code(text) is 'What makes two links the same invitation: the code, without what WhatsApp appends.';

-- ── the tables ──────────────────────────────────────────────────────────────────────────────────────────────
do $keys$
begin
  if not exists (select 1 from pg_constraint where conrelid = 'public.workspace_roles'::regclass and conname = 'workspace_roles_workspace_id_id_key') then
    alter table public.workspace_roles add constraint workspace_roles_workspace_id_id_key unique (workspace_id, id);
  end if;
end
$keys$;

create table public.workspace_whatsapp_groups (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 80),
  purpose text not null default '' check (char_length(purpose) <= 300),
  -- the form the old column asks for; the full check stands in whatsapp_link_ok and judges every new link
  link text not null default '' check (link = '' or link ~ '^https://chat\.whatsapp\.com/'),
  -- one higher with each new link; a report that the link does not work names the one it is about
  link_version int not null default 1 check (link_version >= 1),
  audience text not null default 'everybody' check (audience in ('everybody', 'roles', 'activity', 'class', 'course', 'site')),
  base_roles text[] not null default '{}' check (base_roles <@ array['owner', 'co_owner', 'admin', 'member']),
  -- when what the group is for is deleted, the reference is empty and the group is for nobody until somebody says for whom
  category_id uuid,
  service_id uuid,
  course_series_id uuid,
  site_id uuid,
  sort_order int not null default 0,
  in_use boolean not null default true,
  older_apps boolean not null default false,
  value_changes jsonb not null default '{}'::jsonb,
  unique (workspace_id, id),
  check (audience = 'roles' or base_roles = '{}'),
  check (audience = 'activity' or category_id is null),
  check (audience = 'class' or service_id is null),
  check (audience = 'course' or course_series_id is null),
  check (audience = 'site' or site_id is null),
  foreign key (workspace_id, category_id) references public.service_categories (workspace_id, id) on delete set null (category_id),
  foreign key (workspace_id, service_id) references public.services (workspace_id, id) on delete set null (service_id),
  foreign key (workspace_id, course_series_id) references public.session_course_series (workspace_id, id) on delete set null (course_series_id),
  foreign key (workspace_id, site_id) references public.sites (workspace_id, id) on delete set null (site_id)
);
select public.ensure_system_columns('workspace_whatsapp_groups');
select public.ensure_table_guards('public.workspace_whatsapp_groups', array['workspaceSettings', 'manageIntegrations']);
revoke select on public.workspace_whatsapp_groups from authenticated;
create unique index workspace_whatsapp_groups_older on public.workspace_whatsapp_groups (workspace_id) where older_apps;
comment on table public.workspace_whatsapp_groups is 'The WhatsApp groups of a business, each with its link and the people it is for. Read through functions only.';

create table public.workspace_whatsapp_group_roles (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  group_id uuid not null,
  role_id uuid not null,
  unique (workspace_id, id),
  unique (group_id, role_id),
  foreign key (workspace_id, group_id) references public.workspace_whatsapp_groups (workspace_id, id) on delete cascade,
  foreign key (workspace_id, role_id) references public.workspace_roles (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('workspace_whatsapp_group_roles');
select public.ensure_table_guards('public.workspace_whatsapp_group_roles', array['workspaceSettings', 'manageIntegrations']);
revoke select on public.workspace_whatsapp_group_roles from authenticated;
comment on table public.workspace_whatsapp_group_roles is 'The roles of the business''s own a WhatsApp group is for.';

create table public.workspace_whatsapp_group_marks (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  group_id uuid not null,
  member_id uuid not null,
  joined_at timestamptz,
  -- the link the person says does not work
  broken_version int,
  unique (workspace_id, id),
  unique (group_id, member_id),
  foreign key (workspace_id, group_id) references public.workspace_whatsapp_groups (workspace_id, id) on delete cascade,
  foreign key (workspace_id, member_id) references public.members (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('workspace_whatsapp_group_marks');
select public.ensure_table_guards('public.workspace_whatsapp_group_marks', array['workspaceSettings']);
revoke select on public.workspace_whatsapp_group_marks from authenticated;
comment on table public.workspace_whatsapp_group_marks is 'What a person said of a WhatsApp group for themselves: that they are in it, and that its link does not work.';

create table public.workspace_whatsapp_links_replaced (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  code text not null,
  unique (workspace_id, id),
  unique (workspace_id, code)
);
select public.ensure_system_columns('workspace_whatsapp_links_replaced');
select public.ensure_table_guards('public.workspace_whatsapp_links_replaced', array['workspaceSettings']);
revoke select on public.workspace_whatsapp_links_replaced from authenticated;
comment on table public.workspace_whatsapp_links_replaced is 'The invitations older apps were shown and that are no longer the ones to show: a page that still holds one does not bring it back.';

-- ── the group older apps see ────────────────────────────────────────────────────────────────────────────────
create or replace function public.whatsapp_group_for_older_apps(p_workspace_id uuid)
 returns text
 language sql
 stable security definer
 set search_path to 'public'
as $function$
select coalesce((select g.link from public.workspace_whatsapp_groups g
                    where g.workspace_id = p_workspace_id and g.older_apps and g.in_use and g.audience = 'everybody'), '')
$function$;
revoke execute on function public.whatsapp_group_for_older_apps(uuid) from public, anon, authenticated;
comment on function public.whatsapp_group_for_older_apps(uuid) is 'What workspaces.whatsapp_group holds: the link of the marked group while it is in use and for everybody, otherwise nothing.';

create or replace function public.whatsapp_group_link_changed()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if old.link is not distinct from new.link then
    return new;
  end if;
  new.link_version := old.link_version + 1;
  return new;
end;
$function$;
revoke execute on function public.whatsapp_group_link_changed() from public, anon, authenticated;
comment on function public.whatsapp_group_link_changed() is 'Counts the links of a WhatsApp group.';

create trigger workspace_whatsapp_groups_link before update of link on public.workspace_whatsapp_groups
  for each row execute function public.whatsapp_group_link_changed();

create or replace function public.whatsapp_group_follow()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_workspace uuid := coalesce(new.workspace_id, old.workspace_id);
begin
  -- the business itself is being deleted
  if not exists (select 1 from public.workspaces w where w.id = v_workspace) then
    return null;
  end if;
  if tg_op <> 'INSERT' then
    if old.older_apps and old.link <> ''
       and (tg_op = 'DELETE' or not new.older_apps or public.whatsapp_link_code(new.link) <> public.whatsapp_link_code(old.link)) then
      insert into public.workspace_whatsapp_links_replaced (workspace_id, code) values (v_workspace, public.whatsapp_link_code(old.link))
      on conflict (workspace_id, code) do nothing;
    end if;
    if tg_op = 'DELETE' or new.link <> old.link then
      update public.events e set payload = e.payload || jsonb_build_object('ended', 'link_replaced', 'ended_at', now())
       where e.workspace_id = v_workspace and e.type = 'whatsapp_link_broken' and e.payload ->> 'group' = old.id::text and not (e.payload ? 'ended');
    end if;
  end if;
  if tg_op <> 'DELETE' and new.older_apps and new.link <> '' then
    delete from public.workspace_whatsapp_links_replaced r where r.workspace_id = v_workspace and r.code = public.whatsapp_link_code(new.link);
  end if;
  -- an older app is writing the row of the business right now: that write puts the column right itself
  if coalesce(current_setting('deskilo.whatsapp_older_write', true), '') <> 'on' then
    update public.workspaces w set whatsapp_group = public.whatsapp_group_for_older_apps(v_workspace)
     where w.id = v_workspace and w.whatsapp_group is distinct from public.whatsapp_group_for_older_apps(v_workspace);
  end if;
  return null;
end;
$function$;
revoke execute on function public.whatsapp_group_follow() from public, anon, authenticated;
comment on function public.whatsapp_group_follow() is 'After a change of a WhatsApp group: the column older apps read follows, a replaced link is remembered, and the notice about it ends.';

create trigger workspace_whatsapp_groups_follow after insert or update or delete on public.workspace_whatsapp_groups
  for each row execute function public.whatsapp_group_follow();

create or replace function public.whatsapp_group_older_write()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_shown text := public.whatsapp_group_for_older_apps(new.id);
  v_sent text := btrim(new.whatsapp_group);
  v_group public.workspace_whatsapp_groups;
begin
  -- the column follows its group, or is sent back as it was shown (also the empty one of a group that is not for everybody)
  if v_sent = v_shown then
    new.whatsapp_group := v_shown;
    return new;
  end if;
  select * into v_group from public.workspace_whatsapp_groups g where g.workspace_id = new.id and g.older_apps for update;
  new.whatsapp_group := v_shown;
  if v_sent <> '' then
    if v_group.link = v_sent then
      return new;
    end if;
    -- a page that was opened before the link was replaced or its group deleted; a page as fresh as the row means what it sends
    if coalesce(current_setting('deskilo.whatsapp_page', true), '') <> 'fresh' and (v_group.id is null or v_group.link <> '')
       and exists (select 1 from public.workspace_whatsapp_links_replaced r
                    where r.workspace_id = new.id and r.code = public.whatsapp_link_code(v_sent)) then
      return new;
    end if;
    if not public.whatsapp_link_ok(v_sent) then
      raise exception 'this is not an invitation into a WhatsApp group' using errcode = 'DKX02', detail = 'whatsapp_link_malformed';
    end if;
  end if;
  perform set_config('deskilo.whatsapp_older_write', 'on', true);
  if v_group.id is null then
    -- a business without the marked group: the link an older app enters makes it, under the name of the business
    insert into public.workspace_whatsapp_groups (workspace_id, name, link, older_apps)
    values (new.id, coalesce(nullif(left(btrim(new.name), 80), ''), 'WhatsApp'), v_sent, true);
  else
    update public.workspace_whatsapp_groups g
       set link = v_sent, value_changes = g.value_changes || jsonb_build_object('link', jsonb_build_object('at', now(), 'by', auth.uid()))
     where g.id = v_group.id;
  end if;
  perform set_config('deskilo.whatsapp_older_write', '', true);
  new.whatsapp_group := public.whatsapp_group_for_older_apps(new.id);
  return new;
end;
$function$;
revoke execute on function public.whatsapp_group_older_write() from public, anon, authenticated;
comment on function public.whatsapp_group_older_write() is 'Takes what an older app writes into workspaces.whatsapp_group to the group marked for older apps, and to its link alone.';

create or replace function public.whatsapp_group_first_link()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if not public.whatsapp_link_ok(new.whatsapp_group) then
    raise exception 'this is not an invitation into a WhatsApp group' using errcode = 'DKX02', detail = 'whatsapp_link_malformed';
  end if;
  insert into public.workspace_whatsapp_groups (workspace_id, name, link, older_apps)
  values (new.id, coalesce(nullif(left(btrim(new.name), 80), ''), 'WhatsApp'), new.whatsapp_group, true);
  return null;
end;
$function$;
revoke execute on function public.whatsapp_group_first_link() from public, anon, authenticated;
comment on function public.whatsapp_group_first_link() is 'Makes the group of a business that is created with a link.';

-- BEGIN UPGRADE 1466_whatsapp_groups.sql
-- every link that is there becomes the marked group, as it stands: one that would not pass the full check is kept, shown to older apps
-- as before, and named to those who manage the groups (link_ok)
insert into public.workspace_whatsapp_groups (workspace_id, name, link, older_apps)
select w.id, coalesce(nullif(left(btrim(w.name), 80), ''), 'WhatsApp'), w.whatsapp_group, true
  from public.workspaces w
 where w.whatsapp_group <> '' and not exists (select 1 from public.workspace_whatsapp_groups g where g.workspace_id = w.id and g.older_apps);
-- END UPGRADE
-- after workspaces_delegated_columns in the order of the names: who may write the column is decided there, on what was sent
create trigger workspaces_whatsapp_group_written before update of whatsapp_group on public.workspaces
  for each row execute function public.whatsapp_group_older_write();
create trigger workspaces_whatsapp_group_first after insert on public.workspaces
  for each row when (new.whatsapp_group <> '') execute function public.whatsapp_group_first_link();

-- ── for whom ────────────────────────────────────────────────────────────────────────────────────────────────
create or replace function public.whatsapp_group_is_for(p_group public.workspace_whatsapp_groups, p_member public.members)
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
       where s.workspace_id = p_group.workspace_id and s.state in ('draft', 'scheduled', 'completed') and s.ends_at > now()
         and case p_group.audience when 'class' then s.service_id = p_group.service_id
                                   when 'course' then s.course_series_id = p_group.course_series_id
                                   else v.category_id = p_group.category_id end
         and (public.session_leads(s.id, p_member.id)
              -- a place, not a wish for one: neither the waiting list, nor an offered or unpaid place, nor a cancelled one
              or exists (select 1 from public.session_bookings b where b.session_id = s.id and b.member_id = p_member.id
                            and b.state in ('booked', 'attended', 'no_show'))
              or exists (select 1 from public.session_enrolments e where e.course_series_id = s.course_series_id and e.member_id = p_member.id
                            and e.state = 'active'))) end
$function$;
revoke execute on function public.whatsapp_group_is_for(public.workspace_whatsapp_groups, public.members) from public, anon, authenticated;
comment on function public.whatsapp_group_is_for(public.workspace_whatsapp_groups, public.members) is 'Whether a WhatsApp group is for a person now. Of an activity, a class or a course are those who lead or have a place in a date that is not over.';

create or replace function public.whatsapp_group_mine(p_workspace_id uuid)
 returns setof public.workspace_whatsapp_groups
 language sql
 stable security definer
 set search_path to 'public'
as $function$
select g.* from public.workspace_whatsapp_groups g
    join public.members m on m.workspace_id = g.workspace_id and m.user_id = auth.uid() and m.status = 'active'
   where g.workspace_id = p_workspace_id and auth.uid() is not null and not public.mcp_is_delegated()
     and public.feature_effective(p_workspace_id, 'whatsappIntegration')
     and g.in_use and g.link <> '' and public.whatsapp_group_is_for(g, m)
$function$;
revoke execute on function public.whatsapp_group_mine(uuid) from public, anon, authenticated;
comment on function public.whatsapp_group_mine(uuid) is 'The WhatsApp groups in use that are for the caller now.';

create or replace function public.my_whatsapp_groups_v1(p_workspace_id uuid)
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'name', g.name, 'purpose', g.purpose, 'link', g.link, 'link_version', g.link_version,
           'open_to_everybody', g.audience = 'everybody',
           'joined', k.joined_at is not null, 'broken', coalesce(k.broken_version = g.link_version, false)) order by g.sort_order, g.name, g.id), '[]'::jsonb)
    from public.whatsapp_group_mine(p_workspace_id) g
    left join (public.workspace_whatsapp_group_marks k join public.members m on m.id = k.member_id and m.user_id = auth.uid()) on k.group_id = g.id
$function$;
revoke execute on function public.my_whatsapp_groups_v1(uuid) from public, anon;
grant execute on function public.my_whatsapp_groups_v1(uuid) to authenticated;
comment on function public.my_whatsapp_groups_v1(uuid) is 'The WhatsApp groups meant for the caller, with the link and what the caller said of each; an empty list for everybody else.';

create or replace function public.whatsapp_group_open_v1(p_workspace_id uuid, p_group_id uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare
  v_group public.workspace_whatsapp_groups;
begin
  select * into v_group from public.whatsapp_group_mine(p_workspace_id) g where g.id = p_group_id;
  if v_group.id is null then
    raise exception 'there is no such group for you' using errcode = 'DKN01', detail = 'whatsapp_group_unknown';
  end if;
  return jsonb_build_object('id', v_group.id, 'name', v_group.name, 'purpose', v_group.purpose, 'link', v_group.link, 'link_version', v_group.link_version);
end;
$function$;
revoke execute on function public.whatsapp_group_open_v1(uuid, uuid) from public, anon;
grant execute on function public.whatsapp_group_open_v1(uuid, uuid) to authenticated;
comment on function public.whatsapp_group_open_v1(uuid, uuid) is 'The present link of one WhatsApp group, for somebody it is meant for; one refusal for every other case.';

-- ── what a person says of a group ───────────────────────────────────────────────────────────────────────────
create unique index whatsapp_link_broken_once on public.events ((payload ->> 'group')) where type = 'whatsapp_link_broken' and not (payload ? 'ended');

create or replace function public.whatsapp_group_mark_v1(p_workspace_id uuid, p_group_id uuid, p_mark text, p_on boolean, p_link_version integer default null)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  -- so many people have to say that a link does not work before those who manage the groups are told
  c_reports constant int := 3;
  v_group public.workspace_whatsapp_groups;
  v_me public.members;
  v_mark public.workspace_whatsapp_group_marks;
  v_owner uuid;
  v_counted boolean := true;
begin
  -- the business before its group, as the saves do; the group is held so that the third report sees the two others
  perform 1 from public.workspaces w where w.id = p_workspace_id for key share;
  perform 1 from public.workspace_whatsapp_groups g where g.workspace_id = p_workspace_id and g.id = p_group_id for update;
  perform public.whatsapp_group_open_v1(p_workspace_id, p_group_id);
  if p_on is null or coalesce(p_mark, '') not in ('joined', 'broken') or (p_mark = 'broken' and p_on and p_link_version is null) then
    raise exception 'a mark says joined or broken, and of which link' using errcode = 'DKX02', detail = 'mark_malformed';
  end if;
  select * into v_group from public.workspace_whatsapp_groups g where g.id = p_group_id;
  v_me := public.my_active_member(p_workspace_id);
  if p_mark = 'broken' and p_on and p_link_version <> v_group.link_version then
    v_counted := false;
  else
    insert into public.workspace_whatsapp_group_marks as k (workspace_id, group_id, member_id, joined_at, broken_version)
    values (p_workspace_id, p_group_id, v_me.id, case when p_mark = 'joined' and p_on then now() end,
            case when p_mark = 'broken' and p_on then v_group.link_version end)
    on conflict (group_id, member_id) do update
      set joined_at = case when p_mark <> 'joined' then k.joined_at when p_on then coalesce(k.joined_at, now()) end,
          broken_version = case when p_mark <> 'broken' then k.broken_version else excluded.broken_version end;
  end if;
  if p_mark = 'broken' and p_on and v_counted
     and (v_me.is_owner or v_me.is_admin or v_me.co_owner = 'active'
          or (select count(*) from public.workspace_whatsapp_group_marks k join public.members m on m.id = k.member_id and m.status = 'active'
               where k.group_id = p_group_id and k.broken_version = v_group.link_version) >= c_reports) then
    -- in the name of the business: who reported a link is told to nobody
    select m.id into v_owner from public.members m
     where m.workspace_id = p_workspace_id and m.is_owner and m.status = 'active' order by m.joined_at, m.id limit 1;
    if v_owner is not null then
      insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
      values (p_workspace_id, 'whatsapp_link_broken', 'created', v_owner, v_owner, jsonb_build_object('group', p_group_id, 'name', v_group.name), 'applied')
      on conflict ((payload ->> 'group')) where type = 'whatsapp_link_broken' and not (payload ? 'ended') do nothing;
    end if;
  end if;
  select * into v_mark from public.workspace_whatsapp_group_marks k where k.group_id = p_group_id and k.member_id = v_me.id;
  return jsonb_build_object('id', p_group_id, 'joined', v_mark.joined_at is not null,
                            'broken', coalesce(v_mark.broken_version = v_group.link_version, false), 'counted', v_counted, 'link_version', v_group.link_version);
end;
$function$;
revoke execute on function public.whatsapp_group_mark_v1(uuid, uuid, text, boolean, integer) from public, anon;
grant execute on function public.whatsapp_group_mark_v1(uuid, uuid, text, boolean, integer) to authenticated;
comment on function public.whatsapp_group_mark_v1(uuid, uuid, text, boolean, integer) is 'Says for the caller alone that they are in a WhatsApp group, or that the link they were shown does not work; both can be taken back.';

-- ── for those who manage them ───────────────────────────────────────────────────────────────────────────────
create or replace function public.whatsapp_groups_guard(p_workspace_id uuid)
 returns void
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not (public.is_owner_of(p_workspace_id) or public.has_permission(p_workspace_id, 'workspaceSettings')
             or public.has_permission(p_workspace_id, 'manageIntegrations')) then
    raise exception 'not allowed to manage the WhatsApp groups' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'whatsappIntegration') then
    raise exception 'the WhatsApp groups are off' using errcode = 'DKN01';
  end if;
end;
$function$;
revoke execute on function public.whatsapp_groups_guard(uuid) from public, anon, authenticated;
comment on function public.whatsapp_groups_guard(uuid) is 'Lets those through who may write the WhatsApp link of the business: the owners, and whoever has the settings or the integrations.';

create or replace function public.whatsapp_group_values(p_group public.workspace_whatsapp_groups)
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
select jsonb_build_object('name', p_group.name, 'purpose', p_group.purpose, 'link', p_group.link, 'in_use', p_group.in_use,
    'audience', jsonb_build_object('kind', p_group.audience) || case p_group.audience
      when 'everybody' then '{}'::jsonb
      when 'roles' then jsonb_build_object('roles', (
        select coalesce(jsonb_agg(x.r order by x.r collate "C"), '[]'::jsonb)
          from (select unnest(p_group.base_roles) as r
                union select gr.role_id::text from public.workspace_whatsapp_group_roles gr where gr.group_id = p_group.id) x))
      else jsonb_build_object('id', coalesce(p_group.category_id, p_group.service_id, p_group.course_series_id, p_group.site_id)) end)
$function$;
revoke execute on function public.whatsapp_group_values(public.workspace_whatsapp_groups) from public, anon, authenticated;
comment on function public.whatsapp_group_values(public.workspace_whatsapp_groups) is 'The values a WhatsApp group is saved with, in the form in which two of them are the same.';

create or replace function public.whatsapp_group_sent(p jsonb)
 returns jsonb
 language sql
 immutable
 set search_path to 'public'
as $function$
select coalesce(jsonb_object_agg(e.key, case
      when e.key in ('name', 'purpose', 'link') then to_jsonb(btrim(coalesce(e.value #>> '{}', '')))
      when e.key = 'audience' and jsonb_typeof(e.value) = 'object' then jsonb_build_object('kind', e.value -> 'kind') || case
        when e.value ->> 'kind' = 'everybody' then '{}'::jsonb
        when e.value ->> 'kind' = 'roles' then jsonb_build_object('roles', (
          select coalesce(jsonb_agg(distinct r collate "C" order by r collate "C"), '[]'::jsonb)
            from jsonb_array_elements_text(case when jsonb_typeof(e.value -> 'roles') = 'array' then e.value -> 'roles' else '[]'::jsonb end) r))
        else jsonb_build_object('id', e.value -> 'id') end
      else e.value end), '{}'::jsonb)
    from jsonb_each(case when jsonb_typeof(p) = 'object' then p else '{}'::jsonb end) e
$function$;
revoke execute on function public.whatsapp_group_sent(jsonb) from public, anon, authenticated;
comment on function public.whatsapp_group_sent(jsonb) is 'What a form sent for a WhatsApp group, in the form in which two values are the same.';

create or replace function public.whatsapp_groups_v1(p_workspace_id uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
begin
  perform public.whatsapp_groups_guard(p_workspace_id);
  return (select coalesce(jsonb_agg(public.whatsapp_group_values(g) || jsonb_build_object('id', g.id, 'older_apps', g.older_apps,
            'link_version', g.link_version, 'link_ok', public.whatsapp_link_ok(g.link),
            'reports', (select count(*) from public.workspace_whatsapp_group_marks k join public.members m on m.id = k.member_id and m.status = 'active'
                         where k.group_id = g.id and k.broken_version = g.link_version)) order by g.sort_order, g.name, g.id), '[]'::jsonb)
            from public.workspace_whatsapp_groups g where g.workspace_id = p_workspace_id);
end;
$function$;
revoke execute on function public.whatsapp_groups_v1(uuid) from public, anon;
grant execute on function public.whatsapp_groups_v1(uuid) to authenticated;
comment on function public.whatsapp_groups_v1(uuid) is 'All WhatsApp groups of a business for those who manage them, with how many people say that the present link does not work.';

create or replace function public.whatsapp_group_save_v1(p_workspace_id uuid, p_group_id uuid, p_request_id uuid, p_seen jsonb, p_changes jsonb)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_columns constant text[] := array['name', 'purpose', 'link', 'audience', 'in_use'];
  v_digest text;
  v_done jsonb;
  v_row public.workspace_whatsapp_groups;
  v_held jsonb := '{"purpose": "", "audience": {"kind": "everybody"}, "in_use": true}'::jsonb;
  v_will jsonb;
  v_notes jsonb;
  v_kind text;
  v_ref uuid;
  v_roles text[] := '{}';
  v_own uuid[] := '{}';
  v_problem text;
begin
  perform public.whatsapp_groups_guard(p_workspace_id);
  perform public.seen_changes_check(p_seen, p_changes, v_columns, '{}'::jsonb, p_group_id is null);
  v_digest := md5(coalesce(p_group_id::text, '') || '|' || p_seen::text || '|' || p_changes::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'whatsapp_group_save', v_digest);
  if v_done is not null then
    return v_done;
  end if;
  -- the business first: its row follows the marked group, and the save of the settings holds it first as well
  perform 1 from public.workspaces w where w.id = p_workspace_id for update;
  if p_group_id is not null then
    select * into v_row from public.workspace_whatsapp_groups g where g.id = p_group_id and g.workspace_id = p_workspace_id for update;
    if v_row.id is null then
      raise exception 'there is no such group' using errcode = 'DKX02', detail = 'whatsapp_group_unknown';
    end if;
    v_held := public.whatsapp_group_values(v_row);
  end if;
  v_will := v_held || public.whatsapp_group_sent(p_changes);
  if v_row.id is not null then
    perform public.moved_values_refuse(p_workspace_id, v_columns, '{}'::jsonb, v_held || jsonb_build_object('value_changes', v_row.value_changes),
                                       v_held || public.whatsapp_group_sent(p_seen), v_will, v_held, '{}'::jsonb);
  end if;
  v_kind := v_will -> 'audience' ->> 'kind';
  v_problem := case
    when char_length(coalesce(v_will ->> 'name', '')) not between 1 and 80 then 'name_malformed'
    when char_length(coalesce(v_will ->> 'purpose', '')) > 300 then 'purpose_malformed'
    when jsonb_typeof(v_will -> 'in_use') is distinct from 'boolean' then 'in_use_malformed'
    when coalesce(v_kind, '') not in ('everybody', 'roles', 'activity', 'class', 'course', 'site') then 'audience_malformed'
    -- a link that stands already is not judged again
    when v_will -> 'link' is distinct from v_held -> 'link' and not public.whatsapp_link_ok(v_will ->> 'link') then 'whatsapp_link_malformed'
    when v_row.id is null and not v_will ? 'link' then 'whatsapp_link_malformed' end;
  -- for whom is judged when it changes: a group whose class was deleted can still be renamed or switched off
  if v_problem is null and v_will -> 'audience' is distinct from v_held -> 'audience' then
    begin
      if v_kind = 'roles' then
        select coalesce(array_agg(r) filter (where r in ('owner', 'co_owner', 'admin', 'member')), '{}'),
               coalesce(array_agg(r::uuid) filter (where r not in ('owner', 'co_owner', 'admin', 'member')), '{}')
          into v_roles, v_own from jsonb_array_elements_text(v_will -> 'audience' -> 'roles') r;
        if cardinality(v_roles) + cardinality(v_own) = 0
           or (select count(*) from public.workspace_roles r where r.workspace_id = p_workspace_id and r.id = any (v_own)) <> cardinality(v_own) then
          v_problem := 'audience_unknown';
        end if;
      elsif v_kind <> 'everybody' then
        v_ref := (v_will -> 'audience' ->> 'id')::uuid;
        if not (case v_kind
             when 'activity' then exists (select 1 from public.service_categories x where x.workspace_id = p_workspace_id and x.id = v_ref)
             when 'class' then exists (select 1 from public.services x where x.workspace_id = p_workspace_id and x.id = v_ref)
             when 'course' then exists (select 1 from public.session_course_series x where x.workspace_id = p_workspace_id and x.id = v_ref)
             else exists (select 1 from public.sites x where x.workspace_id = p_workspace_id and x.id = v_ref) end) then
          v_problem := 'audience_unknown';
        end if;
      end if;
    exception when data_exception then
      v_problem := 'audience_malformed';
    end;
  end if;
  if v_problem is not null then
    raise exception 'the WhatsApp group is not valid: %', v_problem using errcode = 'DKX02', detail = v_problem;
  end if;
  select coalesce(jsonb_object_agg(e.key, jsonb_build_object('at', now(), 'by', auth.uid())), '{}'::jsonb) into v_notes
    from jsonb_each(v_will) e where v_row.id is not null and e.value is distinct from v_held -> e.key;
  if v_row.id is null then
    insert into public.workspace_whatsapp_groups (workspace_id, name, purpose, link, in_use, sort_order)
    values (p_workspace_id, v_will ->> 'name', v_will ->> 'purpose', v_will ->> 'link', (v_will ->> 'in_use')::boolean,
            (select coalesce(max(g.sort_order), -1) + 1 from public.workspace_whatsapp_groups g where g.workspace_id = p_workspace_id))
    returning id into p_group_id;
  end if;
  if v_will -> 'audience' is distinct from v_held -> 'audience' then
    delete from public.workspace_whatsapp_group_roles gr where gr.group_id = p_group_id;
    insert into public.workspace_whatsapp_group_roles (workspace_id, group_id, role_id) select p_workspace_id, p_group_id, r from unnest(v_own) r;
    update public.workspace_whatsapp_groups g
       set audience = v_kind, base_roles = v_roles,
           category_id = case when v_kind = 'activity' then v_ref end, service_id = case when v_kind = 'class' then v_ref end,
           course_series_id = case when v_kind = 'course' then v_ref end, site_id = case when v_kind = 'site' then v_ref end
     where g.id = p_group_id;
  end if;
  if v_row.id is not null then
    update public.workspace_whatsapp_groups g
       set name = v_will ->> 'name', purpose = v_will ->> 'purpose', link = v_will ->> 'link', in_use = (v_will ->> 'in_use')::boolean,
           value_changes = g.value_changes || v_notes
     where g.id = p_group_id;
  end if;
  -- the answer is kept for a repeated request, so it holds no link
  return public.request_finish(p_workspace_id, p_request_id, 'whatsapp_group_save', v_digest, jsonb_build_object('id', p_group_id,
    'became_restricted', coalesce(v_row.audience = 'everybody' and v_row.link <> '' and v_kind <> 'everybody', false)));
end;
$function$;
revoke execute on function public.whatsapp_group_save_v1(uuid, uuid, uuid, jsonb, jsonb) from public, anon;
grant execute on function public.whatsapp_group_save_v1(uuid, uuid, uuid, jsonb, jsonb) to authenticated;
comment on function public.whatsapp_group_save_v1(uuid, uuid, uuid, jsonb, jsonb) is 'Saves the changed values of a WhatsApp group when each is still what the form showed; says when a group open to everybody became restricted.';

create or replace function public.whatsapp_groups_order_v1(p_workspace_id uuid, p_group_ids uuid[])
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  perform public.whatsapp_groups_guard(p_workspace_id);
  perform 1 from public.workspaces w where w.id = p_workspace_id for update;
  if (select coalesce(array_agg(g.id order by g.id), '{}') from public.workspace_whatsapp_groups g where g.workspace_id = p_workspace_id)
     is distinct from (select coalesce(array_agg(x order by x), '{}') from unnest(p_group_ids) x) then
    raise exception 'the WhatsApp groups changed meanwhile' using errcode = 'DK409', detail = '{"reason": "changed_meanwhile"}';
  end if;
  update public.workspace_whatsapp_groups g set sort_order = o.place - 1
    from unnest(p_group_ids) with ordinality o(id, place) where g.id = o.id and g.workspace_id = p_workspace_id and g.sort_order <> o.place - 1;
end;
$function$;
revoke execute on function public.whatsapp_groups_order_v1(uuid, uuid[]) from public, anon;
grant execute on function public.whatsapp_groups_order_v1(uuid, uuid[]) to authenticated;
comment on function public.whatsapp_groups_order_v1(uuid, uuid[]) is 'Puts all WhatsApp groups of a business in the order given; which of them older apps see does not depend on it.';

create or replace function public.whatsapp_group_older_apps_v1(p_workspace_id uuid, p_group_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  perform public.whatsapp_groups_guard(p_workspace_id);
  perform 1 from public.workspaces w where w.id = p_workspace_id for update;
  if p_group_id is not null
     and not exists (select 1 from public.workspace_whatsapp_groups g where g.id = p_group_id and g.workspace_id = p_workspace_id) then
    raise exception 'there is no such group' using errcode = 'DKX02', detail = 'whatsapp_group_unknown';
  end if;
  update public.workspace_whatsapp_groups g set older_apps = false where g.workspace_id = p_workspace_id and g.older_apps and g.id is distinct from p_group_id;
  update public.workspace_whatsapp_groups g set older_apps = true where g.workspace_id = p_workspace_id and not g.older_apps and g.id = p_group_id;
end;
$function$;
revoke execute on function public.whatsapp_group_older_apps_v1(uuid, uuid) from public, anon;
grant execute on function public.whatsapp_group_older_apps_v1(uuid, uuid) to authenticated;
comment on function public.whatsapp_group_older_apps_v1(uuid, uuid) is 'Chooses the WhatsApp group older apps see, or none.';

create or replace function public.whatsapp_group_delete_v1(p_workspace_id uuid, p_group_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  perform public.whatsapp_groups_guard(p_workspace_id);
  perform 1 from public.workspaces w where w.id = p_workspace_id for update;
  -- one that is gone already is what was asked for
  delete from public.workspace_whatsapp_groups g where g.id = p_group_id and g.workspace_id = p_workspace_id;
end;
$function$;
revoke execute on function public.whatsapp_group_delete_v1(uuid, uuid) from public, anon;
grant execute on function public.whatsapp_group_delete_v1(uuid, uuid) to authenticated;
comment on function public.whatsapp_group_delete_v1(uuid, uuid) is 'Deletes a WhatsApp group of a business with what people said of it.';

-- ── an older page beside a new link ─────────────────────────────────────────────────────────────────────────
-- restates 0768: 3 of 82 lines change
CREATE OR REPLACE FUNCTION public.save_workspace_settings(p_workspace_id uuid, p_expected_modified timestamp with time zone, p_settings jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_row public.workspaces;
  v_templates jsonb;
  v_same boolean;
begin
  if auth.uid() is null then
    raise exception 'not authenticated' using errcode = 'P0001';
  end if;
  if jsonb_typeof(p_settings) is distinct from 'object' then
    raise exception 'workspace settings are an object' using errcode = 'P0001';
  end if;
  if p_settings ? 'invitation_templates' then
    select coalesce(jsonb_object_agg(e.key, btrim(e.value)), '{}'::jsonb)
      into v_templates
      from jsonb_each_text(coalesce(p_settings->'invitation_templates', '{}'::jsonb)) e
     where btrim(e.value) <> '';
  end if;

  select * into v_row from public.workspaces where id = p_workspace_id for update;
  if v_row.id is null then
    raise exception 'only the owner and co-owners change the workspace settings' using errcode = 'P0001';
  end if;

  if p_expected_modified is not null
     and v_row.modified_datetime is distinct from p_expected_modified then
    v_same :=
          v_row.country_code = coalesce(upper(p_settings->>'country_code'), v_row.country_code)
      and v_row.currency_code = coalesce(upper(p_settings->>'currency_code'), v_row.currency_code)
      and v_row.timezone = coalesce(p_settings->>'timezone', v_row.timezone)
      and coalesce(v_row.whatsapp_group, '') = coalesce(btrim(p_settings->>'whatsapp_group'), v_row.whatsapp_group, '')
      and coalesce(v_row.address, '') = coalesce(btrim(p_settings->>'address'), v_row.address, '')
      and coalesce(v_row.default_locale, '') = coalesce(btrim(p_settings->>'default_locale'), v_row.default_locale, '')
      and v_row.desk_opacity = coalesce((p_settings->>'desk_opacity')::int, v_row.desk_opacity)
      and (not p_settings ? 'paper'
           or coalesce(v_row.paper, '') = coalesce(btrim(p_settings->>'paper'), ''))
      and (v_templates is null or coalesce(v_row.invitation_templates, '{}'::jsonb) = v_templates)
      and (not p_settings ? 'invitation_templates' or coalesce(v_row.invitation_template, '') = '')
      and (not p_settings ? 'new_member_defaults'
           or coalesce(v_row.billing_rules, '{}'::jsonb)->'new_member_defaults' = p_settings->'new_member_defaults');
    if v_same then
      return jsonb_build_object('status', 'unchanged', 'workspace', to_jsonb(v_row));
    end if;
    raise exception using
      errcode = 'DK409',
      message = 'the workspace settings changed since they were opened';
  end if;

  -- the form is as fresh as the row: a link it sends is one its person chose, also when it stood here before (whatsapp_group_older_write)
  perform set_config('deskilo.whatsapp_page', case when p_expected_modified is null then '' else 'fresh' end, true);
  update public.workspaces set
    country_code = coalesce(upper(p_settings->>'country_code'), country_code),
    currency_code = coalesce(upper(p_settings->>'currency_code'), currency_code),
    timezone = coalesce(p_settings->>'timezone', timezone),
    whatsapp_group = coalesce(btrim(p_settings->>'whatsapp_group'), whatsapp_group),
    address = coalesce(btrim(p_settings->>'address'), address),
    default_locale = coalesce(btrim(p_settings->>'default_locale'), default_locale),
    desk_opacity = coalesce((p_settings->>'desk_opacity')::int, desk_opacity),
    -- #3852 -- absent keeps the paper; '' follows the country.
    paper = case when p_settings ? 'paper' then nullif(btrim(p_settings->>'paper'), '') else paper end,
    invitation_templates = coalesce(v_templates, invitation_templates),
    -- #486 — the per-language templates replace the legacy single one.
    invitation_template = case when v_templates is null then invitation_template else '' end
   where id = p_workspace_id
  returning * into v_row;
  perform set_config('deskilo.whatsapp_page', '', true);
  if v_row.id is null then
    raise exception 'only the owner and co-owners change the workspace settings' using errcode = 'P0001';
  end if;

  if p_settings ? 'new_member_defaults' then
    perform public.set_billing_rule(p_workspace_id, 'new_member_defaults',
      p_settings->'new_member_defaults');
    select * into v_row from public.workspaces where id = p_workspace_id;
  end if;

  return jsonb_build_object('status', 'saved', 'workspace', to_jsonb(v_row));
end $function$;

-- ── what travels, and what a shared text may not hold ───────────────────────────────────────────────────────
create or replace function public.whatsapp_link_words(p_workspace_id uuid)
 returns setof text
 language sql
 stable security definer
 set search_path to 'public'
as $function$
select distinct x from public.workspace_whatsapp_groups g, unnest(array[g.link, public.whatsapp_link_code(g.link)]) x
   where g.workspace_id = p_workspace_id and char_length(x) >= 4
$function$;
revoke execute on function public.whatsapp_link_words(uuid) from public, anon, authenticated;
comment on function public.whatsapp_link_words(uuid) is 'Every WhatsApp link of a business and its code, for the checks of a text that is shared.';

-- the link of the business stays with it
-- restates 0177: 1 of 108 lines change
CREATE OR REPLACE FUNCTION public.export_workspace_configuration(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare w public.workspaces;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'exportData') then
    raise exception 'only an owner exports the configuration';
  end if;
  select * into w from public.workspaces where id = p_workspace_id;
  if w.id is null then raise exception 'unknown workspace'; end if;
  return jsonb_build_object(
    'workspace', jsonb_build_object(
      -- #4028: the source's currency and country, facts an import compares
      'currency_code', w.currency_code,
      'country_code', w.country_code,
      'address', coalesce(w.address, ''),
      'street', coalesce(w.street, ''),
      'postal_code', coalesce(w.postal_code, ''),
      'city', coalesce(w.city, ''),
      'default_locale', coalesce(w.default_locale, ''),
      'desk_opacity', coalesce(w.desk_opacity, 100),
      'paper', w.paper,
      'invitation_template', coalesce(w.invitation_template, ''),
      'invitation_templates', coalesce(w.invitation_templates, '{}'::jsonb),
      'vat_regime', coalesce(w.vat_regime, 'not_subject'),
      'vat_id', coalesce(w.vat_id, ''),
      'legal_id', coalesce(w.legal_id, ''),
      'tax_exemption_reason', coalesce(w.tax_exemption_reason, ''),
      'vat_account', coalesce(w.vat_account, ''),
      'subscription_vat_rate', (select r.label from public.vat_rates r where r.id = w.subscription_vat_rate_id),
      'booking_rules', coalesce(w.booking_rules, '{}'::jsonb),
      'subscription_levels', coalesce(w.subscription_levels, '{}'::jsonb),
      'billing_rules', coalesce(w.billing_rules, '{}'::jsonb),
      'dunning_rules', coalesce(w.dunning_rules, '{}'::jsonb),
      'invoice_legal', coalesce(w.invoice_legal, '{}'::jsonb),
      'role_permissions', coalesce(w.role_permissions, '{}'::jsonb),
      'invoice_pdf_template', coalesce(w.invoice_pdf_template, '{}'::jsonb),
      'feature_flags', public.resolved_feature_flags(w.feature_flags),
      'payment_instructions', coalesce(w.payment_instructions, '{}'::jsonb),
      'business_kind', coalesce(public.setting_value(p_workspace_id, 'business.kind') #>> '{}', ''),
      'business_more_kinds', coalesce(public.setting_value(p_workspace_id, 'business.more_kinds') #>> '{}', ''),
      'lexicon', coalesce(w.lexicon, '{}'::jsonb),
      'branding', coalesce(w.branding, '{}'::jsonb)),
    'tables', case when public.has_permission(p_workspace_id, 'manageConfiguration')
        then jsonb_build_object('workspace_setup_journeys', public.configuration_setup_export(p_workspace_id)) else '{}'::jsonb end || jsonb_build_object(
      'vat_rates', coalesce((select jsonb_agg(jsonb_build_object(
          'label', r.label, 'percent', r.percent, 'category', r.category,
          'is_default', r.is_default, 'active', r.active, 'group_key', r.group_key,
          'outside_base', r.outside_base, 'exemption_reason', r.exemption_reason,
          'valid_from', r.valid_from, 'valid_to', r.valid_to,
          'supersedes', (select s.label from public.vat_rates s where s.id = r.supersedes_id))
          order by r.label, r.percent) from public.vat_rates r where r.workspace_id = p_workspace_id), '[]'::jsonb),
      'fee_bands', coalesce((select jsonb_agg(jsonb_build_object(
          'from_pct', b.from_pct, 'to_pct', b.to_pct, 'fee_cents', b.fee_cents,
          'overage_fee_cents', b.overage_fee_cents)
          order by b.from_pct) from public.fee_bands b where b.workspace_id = p_workspace_id), '[]'::jsonb),
      'packages', coalesce((select jsonb_agg(jsonb_build_object(
          'name', p.name, 'days', p.days, 'price_cents', p.price_cents, 'active', p.active,
          'vat_rate', (select r.label from public.vat_rates r where r.id = p.vat_rate_id))
          order by p.name) from public.packages p where p.workspace_id = p_workspace_id), '[]'::jsonb),
      'services', public.configuration_rows_export(p_workspace_id, 'services'),
      'workspace_units', public.configuration_rows_export(p_workspace_id, 'workspace_units'),
      'session_rooms', public.configuration_rows_export(p_workspace_id, 'session_rooms'),
      'service_categories', public.configuration_rows_export(p_workspace_id, 'service_categories'),
      'session_entitlement_products', public.configuration_rows_export(p_workspace_id, 'session_entitlement_products'),
      'business_settings', public.configuration_settings_export(p_workspace_id),
      'workspace_field_definitions',
        public.field_definitions_export(p_workspace_id),
      'workspace_roles', public.workspace_roles_export(p_workspace_id),
      'credit_products', coalesce((select jsonb_agg(jsonb_build_object(
          'name', c.name, 'half_days', c.half_days, 'price_cents', c.price_cents,
          'validity_months', c.validity_months, 'active', c.active,
          'sort_order', c.sort_order,
          'vat_rate', (select r.label from public.vat_rates r where r.id = c.vat_rate_id))
          order by c.sort_order, c.name)
        from public.credit_products c where c.workspace_id = p_workspace_id), '[]'::jsonb),
      'closure_days', coalesce((select jsonb_agg(jsonb_build_object(
          'day', c.day::text, 'reason', coalesce(c.reason, ''))
          order by c.day) from public.closure_days c where c.workspace_id = p_workspace_id), '[]'::jsonb),
      'validation_policies', coalesce((select jsonb_agg(jsonb_build_object(
          'event_type', v.event_type, 'required_count', v.required_count,
          'admins_may_validate', v.admins_may_validate, 'owner_required', v.owner_required,
          'auto_validate_admin', v.auto_validate_admin, 'auto_validate_owner', v.auto_validate_owner,
          'validator_scope', v.validator_scope, 'owner_may_self_validate', v.owner_may_self_validate,
          'sequential', v.sequential, 'min_amount_cents', v.min_amount_cents,
          'named_validators', cardinality(coalesce(v.eligible_admin_ids, '{}')) > 0)
          order by v.event_type) from public.validation_policies v where v.workspace_id = p_workspace_id), '[]'::jsonb),
      'sites', coalesce((select jsonb_agg(jsonb_build_object(
          'name', st.name, 'street', st.street, 'postal_code', st.postal_code, 'city', st.city,
          'country_code', st.country_code, 'subdivision', st.subdivision, 'legal_id', st.legal_id, 'is_default', st.is_default,
          'sort_order', st.sort_order, 'vat_id', st.vat_id, 'tax_exemption_reason', st.tax_exemption_reason)
          order by st.is_default desc, st.sort_order, st.name) from public.sites st where st.workspace_id = p_workspace_id), '[]'::jsonb),
      'accessories', coalesce((select jsonb_agg(jsonb_build_object(
          'name', a.name, 'supplement_cents', a.supplement_cents, 'active', a.active, 'sort_order', a.sort_order,
          'vat_rate', (select r.label from public.vat_rates r where r.id = a.vat_rate_id))
          order by a.sort_order, a.name) from public.accessories a where a.workspace_id = p_workspace_id), '[]'::jsonb),
      'number_sequences', coalesce((select jsonb_agg(jsonb_build_object(
          'journal', q.journal, 'prefix', q.prefix, 'suffix', q.suffix,
          'date_part', q.date_part, 'digits', q.digits, 'reset', q.reset,
          'gapless', q.gapless)
          order by q.journal) from public.number_sequences q where q.workspace_id = p_workspace_id), '[]'::jsonb),
      'workspace_documents', coalesce((select jsonb_agg(jsonb_build_object(
          'title', d.title, 'category', d.category, 'provider', d.provider, 'url', d.url, 'min_role', d.min_role)
          order by d.title, d.url) from public.workspace_documents d where d.workspace_id = p_workspace_id), '[]'::jsonb)));
end $function$;

-- restates 0279
CREATE OR REPLACE FUNCTION public.template_wording_check(p_workspace_id uuid, p_config jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  w public.workspaces;
  v_texts jsonb := '{}'::jsonb;
  v_lang text;
  v_text text;
  v_needle text;
  v_needles text[];
begin
  select * into w from public.workspaces where id = p_workspace_id;
  if coalesce(p_config->'workspace'->>'invitation_template', '') <> '' then
    v_texts := jsonb_build_object('default', p_config->'workspace'->>'invitation_template');
  end if;
  if jsonb_typeof(p_config->'workspace'->'invitation_templates') = 'object' then
    v_texts := v_texts || (p_config->'workspace'->'invitation_templates');
  end if;
  if v_texts = '{}'::jsonb then
    return;
  end if;
  v_needles := array(
    select distinct lower(trim(n)) from unnest(array[
      w.name, w.street, w.city, w.postal_code, w.address, w.legal_id, w.vat_id,
      w.whatsapp_group, w.invite_code]) n
     where char_length(trim(coalesce(n, ''))) >= 3
    union
    select lower(k) from public.whatsapp_link_words(p_workspace_id) k
    union
    select distinct lower(trim(v)) from public.members m
      left join public.profiles p on p.id = m.user_id
      left join auth.users u on u.id = m.user_id,
      lateral unnest(array[m.managed_name, p.display_name, u.email::text]) v
     where m.workspace_id = p_workspace_id and char_length(trim(coalesce(v, ''))) >= 3);
  for v_lang, v_text in select key, value #>> '{}' from jsonb_each(v_texts) loop
    foreach v_needle in array v_needles loop
      if position(v_needle in lower(coalesce(v_text, ''))) > 0 then
        raise exception using errcode = 'P0001',
          message = format('the %s invitation text still names this space or its people; use placeholders such as {workspaceName} before publishing it', v_lang);
      end if;
    end loop;
  end loop;
end;
$function$;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
do $patch$
declare
  r record;
  v_def text;
begin
  for r in select * from (values
    ('public.import_workspace_configuration', $a$    whatsapp_group = case when v_ws ? 'whatsapp_group' then v_ws->>'whatsapp_group' else w.whatsapp_group end,
$a$, ''),
    ('public.configuration_text_check', $a$    select distinct lower(btrim(t.display_name)) from public.session_practitioners t$a$,
     $a$    select lower(k) from public.whatsapp_link_words(p_workspace_id) k
    union
    select distinct lower(btrim(t.display_name)) from public.session_practitioners t$a$),
    ('public.member_records_erase', $a$    perform public.customer_addresses_erase(p_workspace, v_id);
$a$, $a$    delete from public.workspace_whatsapp_group_marks where member_id = v_id;
    perform public.customer_addresses_erase(p_workspace, v_id);
$a$)) as p(fn, old, new) loop
    v_def := pg_temp.anchor_replace(pg_get_functiondef(r.fn::regproc), r.old, r.new);
    if v_def is null then
      raise exception '% is not as expected', r.fn using errcode = 'P0001';
    end if;
    execute v_def;
  end loop;
end
$patch$;

-- ── the notice, and what is kept of a person ────────────────────────────────────────────────────────────────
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
    if position(quote_literal('whatsapp_link_broken') in v_def) = 0 then
      execute format('alter table public.%I drop constraint %I', r.table_name, r.constraint_name);
      execute format('alter table public.%I add constraint %I ', r.table_name, r.constraint_name)
        || replace(v_def, 'CHECK (', format('CHECK (%I = %L OR ', r.column_name, 'whatsapp_link_broken'));
    end if;
  end loop;
end
$types$;
-- BEGIN EVENT TYPE ROWS (one row per event type; a new type is one more row)
insert into public.event_type_entries (event_type, waits_for_decision, view_permissions) values
('whatsapp_link_broken', false, '{workspaceSettings,manageIntegrations}')
on conflict (event_type) do update
  set waits_for_decision = excluded.waits_for_decision, view_permissions = excluded.view_permissions;
-- END EVENT TYPE ROWS

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('workspace_whatsapp_groups', 'workspaceSettings'),
('workspace_whatsapp_group_roles', 'workspaceSettings');
-- END EXPORT TABLE ROWS

-- BEGIN PERSONAL EXPORT ROWS (one row per table the personal export reads whole; a new table is appended)
insert into public.personal_export_tables (export_key, table_name, person_column, scope) values
('whatsapp_group_marks', 'workspace_whatsapp_group_marks', 'member_id', 'member');
-- END PERSONAL EXPORT ROWS

insert into public.member_column_decisions (table_name, column_name, decision, new_row_when, reason)
values ('workspace_whatsapp_group_marks', 'member_id', 'stays', null, 'the word of the account that gave it; a record that is joined into another has no account of its own to give one');
select public.member_column_guards_set();

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1466);
