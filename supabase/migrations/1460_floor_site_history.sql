-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (an app of the last release moves a floor as before and means today; it reads nothing new)
--
-- The site of a floor has a first day: what was before a move stays with the site the floor had then.
--
--   * level_sites holds, for each floor, the site it belongs to from a day on. levels.site_id stays the site of now.
--   * Two triggers write it, on the floors and on the sites, so every way a floor changes its site is kept: a move, the
--     deletion of a site, another default site, a plan that is imported or copied, a direct write.
--   * set_level_site takes the day of the move. Without one it means today.
--   * place_path, site_offices_on, purchase_resource_site and reservation_site answer for a day, and the costs of a period
--     are placed line by line on the day of each line.
--   * A floor may not come under two leases on any day from the move on.
--
--   * A floor names a site of its own business, by a reference over both columns.
--
-- What was before this file is not known: each floor that exists gets one row since always with its present site, marked as
-- taken over.

-- a definition with one passage replaced; null when the passage is not there exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- A floor belongs to a site of its own business, or names none and is at the default site. Without the triggers, so that the
-- upgrade asks no lease.
alter table public.levels disable trigger user;
update public.levels l set site_id = null
 where l.site_id is not null and not exists (select 1 from public.sites s where s.id = l.site_id and s.workspace_id = l.workspace_id);
alter table public.levels enable trigger user;
alter table public.levels drop constraint if exists levels_site_id_fkey;
alter table public.levels add constraint levels_site_id_fkey
  foreign key (workspace_id, site_id) references public.sites (workspace_id, id) on delete set null (site_id);

alter table public.levels add constraint levels_workspace_id_id_key unique (workspace_id, id);
create table public.level_sites (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  floor_id uuid not null,
  starts_on date,
  belongs_to uuid,
  named boolean not null,
  site_name text,
  taken_over boolean not null default false,
  foreign key (workspace_id, floor_id) references public.levels (workspace_id, id) on delete cascade,
  unique nulls not distinct (floor_id, starts_on)
);
comment on table public.level_sites is 'The site each floor belongs to from a day on; who recorded it and when stands in the system columns.';
comment on column public.level_sites.starts_on is 'The first day of the floor at this site; empty for the first row, which holds since always.';
comment on column public.level_sites.belongs_to is 'The site, also when the floor names none and the default site counts. No reference: the past of a deleted site stays its own. Empty only while the business has no site at all.';
comment on column public.level_sites.named is 'Whether the floor names the site itself; otherwise it was the default site.';
comment on column public.level_sites.site_name is 'The name the site had when it was deleted; empty while the site exists.';
comment on column public.level_sites.taken_over is 'The row was made from the plan as it stood on the day it was recorded; the site before that day is not known.';
select public.ensure_system_columns('level_sites');
create index level_sites_workspace on public.level_sites (workspace_id);
create index level_sites_site on public.level_sites (belongs_to);
select public.ensure_table_guards('public.level_sites', array['manageSites'], null);
-- no client reads or writes it: level_sites_v1 and set_level_site are the ways in
revoke all on public.level_sites from public, anon, authenticated;

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('level_sites', null);
-- END EXPORT TABLE ROWS

-- A day of a floor names a site of the same business. No foreign key says it, because the row outlives the site it names: a
-- deleted site is asked for only when a row is written, never afterwards.
create function public.level_site_own() returns trigger language plpgsql security definer set search_path = '' as $fn$
begin
  if new.belongs_to is not null
     and not exists (select 1 from public.sites s where s.id = new.belongs_to and s.workspace_id = new.workspace_id) then
    perform public.refuse('DKN04', '{"reason": "site_unknown"}'::jsonb, 'site is not in this workspace');
  end if;
  return new;
end;
$fn$;
revoke execute on function public.level_site_own() from public, anon, authenticated;
create trigger level_site_own before insert or update of workspace_id, belongs_to on public.level_sites
  for each row execute function public.level_site_own();

insert into public.level_sites (workspace_id, floor_id, belongs_to, named, taken_over)
select l.workspace_id, l.id, coalesce(l.site_id, d.id), l.site_id is not null, true
  from public.levels l
  left join public.sites d on d.workspace_id = l.workspace_id and d.is_default;

-- The site of a floor on a day; without a day, now. A floor that names none is at the default site of that day.
create function public.floor_site_on(p_workspace_id uuid, p_floor_id uuid, p_day date, out site_id uuid, out named boolean, out name text)
language sql stable security definer set search_path = '' as $fn$
  select x.site_id, case when h.belongs_to is null then l.site_id is not null else h.named end, coalesce(s.name, h.site_name)
    from public.levels l
    left join public.sites d on d.workspace_id = l.workspace_id and d.is_default
    left join lateral (
      select r.belongs_to, r.named, r.site_name from public.level_sites r
       where r.floor_id = l.id and r.workspace_id = l.workspace_id and p_day is not null and (r.starts_on is null or r.starts_on <= p_day)
       order by r.starts_on desc nulls last limit 1) h on true
    cross join lateral (select coalesce(h.belongs_to, l.site_id, d.id) as site_id) x
    left join public.sites s on s.id = x.site_id and s.workspace_id = l.workspace_id
   where l.id = p_floor_id and l.workspace_id = p_workspace_id
$fn$;
revoke execute on function public.floor_site_on(p_workspace_id uuid, p_floor_id uuid, p_day date, out site_id uuid, out named boolean, out name text) from public, anon, authenticated;

-- Every floor of a business with the sites it had, one row for each stretch of days: from from_day, before until_day. A
-- question over many days joins it once instead of asking floor_site_on for each day.
create function public.floor_site_spans(p_workspace_id uuid)
returns table (floor_id uuid, from_day date, until_day date, site_id uuid, name text, taken_over_on date)
language sql stable security definer set search_path = '' as $fn$
  select l.id, coalesce(h.starts_on, '-infinity'),
         lead(h.starts_on, 1, 'infinity') over (partition by l.id order by h.starts_on nulls first),
         x.site_id, coalesce(s.name, h.site_name),
         case when h.taken_over then public.business_day(p_workspace_id, h.created_datetime) end
    from public.levels l
    left join public.sites d on d.workspace_id = l.workspace_id and d.is_default
    left join public.level_sites h on h.floor_id = l.id and h.workspace_id = l.workspace_id
    cross join lateral (select coalesce(h.belongs_to, l.site_id, d.id) as site_id) x
    left join public.sites s on s.id = x.site_id and s.workspace_id = l.workspace_id
   where l.workspace_id = p_workspace_id
$fn$;
revoke execute on function public.floor_site_spans(uuid) from public, anon, authenticated;

-- Records that a floor belongs to a site from a day on, in place of what was recorded for that day and later. Answers
-- whether that changed anything; what is recorded already is left with its own day and its own author.
create function public.level_site_record(p_workspace_id uuid, p_floor_id uuid, p_site_id uuid, p_named boolean, p_day date)
returns boolean language plpgsql security definer set search_path = '' as $fn$
declare
  v_before public.level_sites;
  v_on public.level_sites;
begin
  -- a business that is being deleted takes its floors and their past with it
  if p_site_id is null or not exists (select 1 from public.workspaces w where w.id = p_workspace_id) then return false; end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into v_on from public.level_sites h
   where h.floor_id = p_floor_id and (h.starts_on is null or h.starts_on <= p_day)
   order by h.starts_on desc nulls last limit 1;
  if v_on.id is not null and v_on.belongs_to is null then
    -- there was no site at all until now, so the first one counts for the past as well
    update public.level_sites h set belongs_to = p_site_id, named = p_named where h.id = v_on.id;
    return true;
  end if;
  if (v_on.belongs_to, v_on.named) is not distinct from (p_site_id, p_named)
     and not exists (select 1 from public.level_sites h where h.floor_id = p_floor_id and h.starts_on > p_day) then
    return false;
  end if;
  delete from public.level_sites h where h.floor_id = p_floor_id and h.starts_on >= p_day;
  select * into v_before from public.level_sites h
   where h.floor_id = p_floor_id order by h.starts_on desc nulls last limit 1;
  if v_before.id is null or (v_before.belongs_to, v_before.named) is distinct from (p_site_id, p_named) then
    insert into public.level_sites (workspace_id, floor_id, starts_on, belongs_to, named)
    values (p_workspace_id, p_floor_id, case when v_before.id is not null then p_day end, p_site_id, p_named);
  end if;
  return true;
end;
$fn$;
revoke execute on function public.level_site_record(uuid, uuid, uuid, boolean, date) from public, anon, authenticated;

-- Keeps the site of a floor from the day it changes. A new floor has its site since always, so a cost of an earlier day
-- that names it is placed; a move with a day of its own was recorded by set_level_site before and changes nothing here.
create function public.level_site_changed() returns trigger language plpgsql security definer set search_path = '' as $fn$
declare
  v_site uuid := coalesce(new.site_id, (public.default_site(new.workspace_id)).id);
begin
  if tg_op = 'INSERT' then
    insert into public.level_sites (workspace_id, floor_id, belongs_to, named)
    values (new.workspace_id, new.id, v_site, new.site_id is not null);
  else
    perform public.level_site_record(new.workspace_id, new.id, v_site, new.site_id is not null, public.workspace_today(new.workspace_id));
  end if;
  return null;
end;
$fn$;
revoke execute on function public.level_site_changed() from public, anon, authenticated;
create trigger floor_site_first after insert on public.levels for each row execute function public.level_site_changed();
-- runs before lease_floor_moved, which reads what this one records: triggers run in the order of their names
create trigger floor_site_changed after update on public.levels for each row
  when (old.site_id is distinct from new.site_id) execute function public.level_site_changed();

-- Another default site: the floors that name no site belong to it from today on.
create function public.level_default_site_changed() returns trigger language plpgsql security definer set search_path = '' as $fn$
begin
  perform public.level_site_record(l.workspace_id, l.id, new.id, false, public.workspace_today(new.workspace_id))
     from public.levels l where l.workspace_id = new.workspace_id and l.site_id is null;
  return null;
end;
$fn$;
revoke execute on function public.level_default_site_changed() from public, anon, authenticated;
create trigger floor_default_site_first after insert on public.sites for each row
  when (new.is_default) execute function public.level_default_site_changed();
create trigger floor_default_site_changed after update on public.sites for each row
  when (new.is_default and not old.is_default) execute function public.level_default_site_changed();

-- A deleted site leaves its name to the days that were its own.
create function public.level_site_gone() returns trigger language plpgsql security definer set search_path = '' as $fn$
begin
  -- not while the whole business is being deleted: its days leave with it
  update public.level_sites set site_name = old.name
   where workspace_id = old.workspace_id and belongs_to = old.id and exists (select 1 from public.workspaces w where w.id = old.workspace_id);
  return old;
end;
$fn$;
revoke execute on function public.level_site_gone() from public, anon, authenticated;
create trigger floor_site_gone before delete on public.sites for each row execute function public.level_site_gone();

-- The first day from which on no period of the books is closed, for a day that lies in or before a closed one; empty for an
-- open day. Never later than today: what happens today is always accepted, as in book_period_dated_guard.
create function public.site_day_open_from(p_workspace_id uuid, p_day date)
returns date language sql stable security definer set search_path = '' as $fn$
  -- least() passes over an empty value, and no closed period has to stay empty
  select case when max(p.period_to) is not null then least(max(p.period_to) + 1, public.workspace_today(p_workspace_id)) end
    from public.book_periods p
   where p.workspace_id = p_workspace_id and p.reopened_at is null and p.period_to >= p_day
$fn$;
revoke execute on function public.site_day_open_from(uuid, date) from public, anon, authenticated;

drop function public.set_level_site(uuid, uuid);
-- Puts a floor to a site from a day on, today when none is given; without a site it is at the default one. What was before
-- the day stays with the site it had. Refused: a day ahead, a day whose move would change a closed period, and a day from
-- which on the floor would be under two leases.
create function public.set_level_site(p_level_id uuid, p_site_id uuid, p_day date default null)
returns void language plpgsql security definer set search_path = 'public' as $fn$
declare
  v_ws uuid;
  v_today date;
  v_day date;
  v_open date;
begin
  select workspace_id into v_ws from public.levels where id = p_level_id;
  if v_ws is null then perform public.refuse('DKN04', '{"reason": "level_unknown"}'::jsonb, 'unknown level'); end if;
  if not public.has_permission(v_ws, 'manageSites') then raise exception 'admins only' using errcode = 'DKN01'; end if;
  if p_site_id is not null then perform public.require_feature(v_ws, 'multiSite'); end if;
  -- two people who move one floor at once: the second waits here and finds what the first recorded
  perform pg_advisory_xact_lock(hashtext(v_ws::text));
  if p_site_id is not null and not exists (select 1 from public.sites where id = p_site_id and workspace_id = v_ws) then
    perform public.refuse('DKN04', '{"reason": "site_unknown"}'::jsonb, 'site is not in this workspace');
  end if;
  v_today := public.workspace_today(v_ws);
  v_day := coalesce(p_day, v_today);
  if v_day > v_today then
    perform public.refuse('DKG11', '{"field": "day", "reason": "ahead"}'::jsonb, 'a floor moves today or on a day that is over');
  end if;
  v_open := public.site_day_open_from(v_ws, v_day);
  if v_day < v_open then
    perform public.refuse('DKG11', jsonb_build_object('field', 'day', 'reason', 'closed', 'open_from', v_open),
      format('the books are closed; the first open day is %s', v_open));
  end if;
  if public.level_site_record(v_ws, p_level_id, coalesce(p_site_id, (public.default_site(v_ws)).id), p_site_id is not null, v_day) then
    update public.levels set site_id = p_site_id where id = p_level_id and site_id is distinct from p_site_id;
    perform public.lease_floors_check(v_ws, array[p_level_id], v_day);
  end if;
end;
$fn$;
revoke execute on function public.set_level_site(uuid, uuid, date) from public, anon;
grant execute on function public.set_level_site(uuid, uuid, date) to authenticated;

-- The sites each floor had, for whoever sets them: the stretches of days in their order, two that follow each other at one
-- site as one. today and open_from bound the day of a move; taken_over_on is the day from which on the past is known.
create function public.level_sites_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = 'public' as $fn$
begin
  perform public.command_actor(p_workspace_id, 'manageSites', 'multiSite');
  return (
    with marked as (
      select s.*, s.site_id is distinct from lag(s.site_id) over (partition by s.floor_id order by s.from_day) as first
        from public.floor_site_spans(p_workspace_id) s
    ), numbered as (
      select m.*, count(*) filter (where m.first) over (partition by m.floor_id order by m.from_day) as n from marked m
    ), spans as (
      select x.floor_id, x.n, x.site_id, max(x.name) as name, min(x.from_day) as from_day, max(x.until_day) as until_day,
             max(x.taken_over_on) as taken_over_on
        from numbered x group by x.floor_id, x.n, x.site_id
    )
    select jsonb_build_object('today', public.workspace_today(p_workspace_id),
             'open_from', public.site_day_open_from(p_workspace_id, '-infinity'),
             'floors', coalesce(jsonb_agg(f.floor order by f.floor_id), '[]'))
      from (select s.floor_id, jsonb_build_object('level_id', s.floor_id, 'spans', jsonb_agg(jsonb_build_object(
                     'site_id', s.site_id, 'name', coalesce(s.name, ''), 'from', nullif(s.from_day, '-infinity'),
                     'to', nullif(s.until_day, 'infinity') - 1, 'taken_over_on', s.taken_over_on) order by s.n)) as floor
              from spans s group by s.floor_id) f);
end;
$fn$;
revoke execute on function public.level_sites_v1(uuid) from public, anon;
grant execute on function public.level_sites_v1(uuid) to authenticated;

-- The way up to a place on a day, from the site down; without a day, now. The floor, the room and the table are those of the
-- plan as it is, only the site of the floor has a past. A site that was deleted answers with the name it had.
create or replace function public.place_path(p_workspace_id uuid, p_kind text, p_id uuid, p_day date)
returns table (depth integer, kind text, id uuid, name text)
language sql stable security definer set search_path = '' as $fn$
  with named as (
    select c.depth, c.kind, c.id, coalesce(l.name, o.name, d.name, s.name) as name
      from public.place_chain(p_kind, p_id) c
      left join public.levels l on c.kind = 'level' and l.id = c.id and l.workspace_id = p_workspace_id
      left join public.offices o on c.kind = 'office' and o.id = c.id and o.workspace_id = p_workspace_id
      left join public.desks d on c.kind = 'desk' and d.id = c.id and d.workspace_id = p_workspace_id
      left join public.seats s on c.kind = 'seat' and s.id = c.id and s.workspace_id = p_workspace_id
  )
  select 0, 'site', t.id, t.name
    from public.sites t
   where p_kind = 'site' and t.workspace_id = p_workspace_id and t.id = p_id
  union all
  select 0, 'site', f.site_id, f.name
    from named n cross join lateral public.floor_site_on(p_workspace_id, n.id, p_day) f
   where n.kind = 'level' and n.name is not null and f.site_id is not null
  union all
  select n.depth, n.kind, n.id, n.name from named n where n.name is not null
  order by 1
$fn$;

drop function public.purchase_resource_site(uuid, text, uuid);
-- The site the floor of a place names itself on a day; without a day, now. found without a site: the floor is at the default
-- site. p_day is the day of the bill whose line names the place.
create function public.purchase_resource_site(p_workspace_id uuid, p_kind text, p_id uuid, p_day date default null)
returns table (found boolean, site_id uuid)
language sql stable security definer set search_path = 'public' as $fn$
  select true, case when f.named then f.site_id end
    from public.place_chain(p_kind, p_id) c
    cross join lateral public.floor_site_on(p_workspace_id, c.id, p_day) f
   where c.kind = 'level' and f.named is not null
$fn$;
revoke execute on function public.purchase_resource_site(uuid, text, uuid, date) from public, anon, authenticated;

-- The site the floor of a booking names itself on the day the booking begins, in the time zone of the business. A site that
-- was deleted since answers with its id and the name it had.
-- restates 1450
create or replace function public.reservation_site(r reservations)
returns sites language sql stable security definer set search_path = 'public' as $fn$
  select case when st.id is not null then st
              else jsonb_populate_record(null::public.sites, jsonb_build_object('id', f.site_id, 'workspace_id', l.workspace_id, 'name', f.name)) end
    from public.place_chain(case when r.level_id is not null then 'level' when r.office_id is not null then 'office'
                                 when r.desk_id is not null then 'desk' else 'seat' end,
                            coalesce(r.level_id, r.office_id, r.desk_id, r.seat_id)) c
    join public.levels l on l.id = c.id
    cross join lateral public.floor_site_on(l.workspace_id, l.id, public.business_day(l.workspace_id, r.starts_at)) f
    left join public.sites st on st.id = f.site_id and st.workspace_id = l.workspace_id
   where c.kind = 'level' and f.named
$fn$;

-- The offices of the floors that belong to a site on a day; without a day, now. The offices are those of the plan as it is.
create or replace function public.site_offices_on(p_workspace_id uuid, p_site_id uuid, p_on date)
returns setof uuid language sql stable security definer set search_path = '' as $fn$
  select o.id
    from public.floor_site_spans(p_workspace_id) f
    join public.offices o on o.level_id = f.floor_id and o.workspace_id = p_workspace_id
   where f.site_id = p_site_id and coalesce(p_on, 'infinity') >= f.from_day
     and (coalesce(p_on, 'infinity') < f.until_day or f.until_day = 'infinity')
   order by o.id;
$fn$;

revoke execute on function public.place_path(uuid, text, uuid, date) from public, anon, authenticated;
revoke execute on function public.reservation_site(reservations) from public, anon, authenticated;
revoke execute on function public.site_offices_on(uuid, uuid, date) from public, anon, authenticated;

-- restates 0675: 17 of 108 lines change
-- A line of a bill stands where its place stood on the day of the bill, now while the bill has none. A site that was deleted
-- since is not written on the line: the place still says it.
create or replace function public.purchase_write_lines(p_workspace_id uuid, p_purchase_id uuid, p_lines jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e jsonb;
  n int := 0;
  v_gross bigint;
  v_net bigint;
  v_tax bigint;
  v_rec bigint;
  v_kind text;
  v_site uuid;
  v_rkind text;
  v_rid uuid;
  v_found boolean;
  v_rsite uuid;
  v_item uuid;
  v_qty numeric;
begin
  if p_lines is null or jsonb_typeof(p_lines) <> 'array'
     or jsonb_array_length(p_lines) not between 1 and 200 then
    perform public.refuse('DKG11', '{"field": "lines", "reason": "count"}'::jsonb, 'a purchase has between 1 and 200 lines');
  end if;
  delete from public.purchase_lines where purchase_id = p_purchase_id;
  for e in select value from jsonb_array_elements(p_lines) loop
    n := n + 1;
    v_gross := (e ->> 'gross_cents')::bigint;
    if v_gross is null or v_gross < 0 then perform public.refuse('DKG11', '{"field": "gross", "reason": "missing"}'::jsonb, 'a line needs a gross amount'); end if;
    v_net := nullif(e ->> 'net_cents', '')::bigint;
    v_tax := nullif(e ->> 'tax_cents', '')::bigint;
    if (v_net is null) <> (v_tax is null) then
      perform public.refuse('DKG11', '{"field": "net", "reason": "incomplete"}'::jsonb, 'net and tax are given together or not at all');
    end if;
    if v_net is not null and v_net + v_tax <> v_gross then
      perform public.refuse('DKG11', '{"field": "gross", "reason": "sum"}'::jsonb, 'net plus tax is not the gross amount');
    end if;
    v_rec := nullif(e ->> 'recoverable_tax_cents', '')::bigint;
    if v_rec is not null and (v_tax is null or v_rec < 0 or v_rec > v_tax) then
      perform public.refuse('DKG11', '{"field": "recoverable_tax", "reason": "range"}'::jsonb, 'the recoverable tax lies between 0 and the tax');
    end if;
    v_kind := coalesce(nullif(e ->> 'recognition_kind', ''), 'unresolved');
    if coalesce((e ->> 'is_service')::boolean, false) and v_kind <> 'operating' then
      perform public.refuse('DKG11', jsonb_build_object('field', format('lines[%s].is_service', n - 1), 'reason', 'not_operating'),
        'a bought service is a day-to-day cost');
    end if;
    -- Where the cost belongs: the space's own site and resource, never
    -- another space's; a resource alone names its site.
    v_site := nullif(e ->> 'cost_site_id', '')::uuid;
    v_rkind := nullif(e ->> 'resource_kind', '');
    v_rid := nullif(e ->> 'resource_id', '')::uuid;
    if (v_rkind is null) <> (v_rid is null) then
      perform public.refuse('DKG11', '{"field": "resource", "reason": "incomplete"}'::jsonb, 'a resource is named by its kind and its id');
    end if;
    if v_rkind is not null then
      if v_rkind not in ('level', 'office', 'desk', 'seat') then
        perform public.refuse('DKN04', '{"field": "resource_kind", "reason": "unknown"}'::jsonb, 'unknown resource kind');
      end if;
      v_found := false;
      v_rsite := null;
      select r.found, r.site_id into v_found, v_rsite
        -- the day of the bill, now while it has none
        from public.purchase_resource_site(p_workspace_id, v_rkind, v_rid, (select coalesce(d.original_date, d.received_on)
               from public.purchase_documents d where d.id = p_purchase_id and d.workspace_id = p_workspace_id)) r;
      if not coalesce(v_found, false) then perform public.refuse('DKN04', '{"field": "resource", "reason": "unknown"}'::jsonb, 'unknown resource'); end if;
      if v_site is not null and v_rsite is not null and v_site <> v_rsite then
        perform public.refuse('DKG11', '{"field": "site", "reason": "other_site"}'::jsonb, 'the resource lies on another site');
      end if;
      -- a site that was deleted since is not written on the line: the place still says it
      v_site := coalesce(v_site, (select s.id from public.sites s where s.id = v_rsite and s.workspace_id = p_workspace_id));
    end if;
    -- #3294 step 4 -- the item the line bought: a catalogue entry of this
    -- space, with how many of it; an item without a quantity is refused.
    v_item := nullif(e ->> 'service_id', '')::uuid;
    v_qty := coalesce(nullif(e ->> 'quantity', '')::numeric, 1);
    if v_item is not null then
      if not exists (select 1 from public.services s
                      where s.id = v_item and s.workspace_id = p_workspace_id) then
        perform public.refuse('DKN04', '{"field": "item", "reason": "unknown"}'::jsonb, 'unknown item');
      end if;
      if nullif(e ->> 'quantity', '') is null or v_qty <= 0 then
        perform public.refuse('DKG11', '{"field": "quantity", "reason": "not_positive"}'::jsonb, 'an item is bought in a quantity above zero');
      end if;
    end if;
    if v_item is not null and not public.unit_is_pickable(p_workspace_id, e ->> 'unit', v_item) then
      perform public.stock_config_refuse(format('lines[%s].unit', n - 1), 'unit_unknown');
    end if;
    if v_site is not null and not exists (
         select 1 from public.sites s where s.id = v_site and s.workspace_id = p_workspace_id) then
      perform public.refuse('DKN04', '{"field": "site", "reason": "unknown"}'::jsonb, 'unknown site');
    end if;
    insert into public.purchase_lines
      (workspace_id, purchase_id, line_no, description, quantity, unit, gross_cents,
       net_cents, tax_cents, tax_rate_percent, recoverable_tax_cents,
       nonrecoverable_tax_cents, tax_component_keys, supply, recognition_kind,
       cost_site_id, resource_kind, resource_id, service_id, is_service)
    values
      (p_workspace_id, p_purchase_id, n, left(coalesce(e ->> 'description', ''), 500),
       v_qty, left(coalesce(e ->> 'unit', ''), 20),
       v_gross, v_net, v_tax, nullif(e ->> 'tax_rate_percent', '')::numeric, v_rec,
       case when v_rec is null then null else v_tax - v_rec end,
       coalesce(array(select jsonb_array_elements_text(e -> 'tax_component_keys')), '{}'),
       e -> 'supply', v_kind, v_site, v_rkind, v_rid, v_item, coalesce((e ->> 'is_service')::boolean, false));
  end loop;
end;
$function$;

revoke execute on function public.purchase_write_lines(uuid, uuid, jsonb) from public, anon, authenticated;

do $patch$
declare
  v_def text;
begin
  -- the costs: each line is placed on its own day before anything is summed
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.kpi_cost_allocation(uuid, text, text)'::regprocedure),
    $a$                                      else (select coalesce(rs.site_id, (public.default_site(p_workspace_id)).id)
                                              from public.purchase_resource_site(
                                              p_workspace_id, ls.resource_kind, ls.resource_id::uuid) rs) end as site_id,$a$,
    $a$                                      -- the day of the line: its document's, or its bank line's
                                      else (select p.id from public.place_path(p_workspace_id, ls.resource_kind,
                                              ls.resource_id::uuid, ls.dated) p where p.depth = 0) end as site_id,$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$'site_id', z.site_id, 'name', coalesce(si.name, ''),$a$,
    $a$'site_id', z.site_id, 'name', coalesce(si.name, (select max(h.site_name) from public.level_sites h
                 where h.workspace_id = p_workspace_id and h.belongs_to = z.site_id), ''),$a$);
  v_def := pg_temp.anchor_replace(v_def, 'left join public.sites si on si.id = z.site_id',
    'left join public.sites si on si.id = z.site_id and si.workspace_id = p_workspace_id');
  if v_def is null then raise exception 'kpi_cost_allocation reads otherwise than expected' using errcode = 'P0001'; end if;
  execute v_def;

  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.kpi_cost_allocation_lines(uuid, text, text, text, uuid)'::regprocedure),
    $a$                and (select coalesce(rs.site_id, (public.default_site(p_workspace_id)).id) from public.purchase_resource_site(
                       p_workspace_id, ls.resource_kind, ls.resource_id::uuid) rs) = p_resource_id))$a$,
    $a$                -- the day of the line, as in the figure
                and (select p.id from public.place_path(p_workspace_id, ls.resource_kind, ls.resource_id::uuid, ls.dated) p
                      where p.depth = 0) = p_resource_id))$a$);
  if v_def is null then raise exception 'kpi_cost_allocation_lines reads otherwise than expected' using errcode = 'P0001'; end if;
  execute v_def;

  -- where a place stands now: the leases ask for the days themselves
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.lease_place_spot(uuid, text, uuid)'::regprocedure),
    $a$    from public.place_path(p_workspace_id, p_kind, p_id, null) p$a$,
    $a$    -- now: whoever asks for another day reads floor_site_spans beside it
    from public.place_path(p_workspace_id, p_kind, p_id, null) p$a$);
  if v_def is null then raise exception 'lease_place_spot reads otherwise than expected' using errcode = 'P0001'; end if;
  execute v_def;
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.place_path_seen(uuid, uuid, text, uuid)'::regprocedure),
    $a$            from public.place_path(p_workspace_id, p_kind, p_id, null) p$a$,
    $a$            -- now: where goods stand has no past
            from public.place_path(p_workspace_id, p_kind, p_id, null) p$a$);
  if v_def is null then raise exception 'place_path_seen reads otherwise than expected' using errcode = 'P0001'; end if;
  execute v_def;
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.session_rooms_place_rule()'::regprocedure),
    $a$    v_ours := exists ($a$, $a$    -- now: only whether the place is one of the business
    v_ours := exists ($a$);
  if v_def is null then raise exception 'session_rooms_place_rule reads otherwise than expected' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

drop function public.lease_floors_check(uuid, uuid[]);
drop function public.lease_places_check(public.premises_leases);
-- Refuses a lease whose places are covered twice, by itself or by another lease that runs. A floor counts for the site it
-- has on each day, so a site leased as a whole covers a floor only while the floor is there. With a day only what is
-- covered twice from that day on is refused, by a lease that has ended since as well: that is how a move is checked.
create function public.lease_places_check(p_lease public.premises_leases, p_from date default null)
returns void language plpgsql stable security definer set search_path = 'public' as $fn$
declare
  c record;
begin
  with floors as materialized (
    select * from public.floor_site_spans(p_lease.workspace_id)
  ), covered as (
    -- one row for each stretch of days a place spends at one site; a site itself has no floor and stays one row
    select p.id, p.lease_id, p.kind, p.place_id, greatest(p.covered_from, f.from_day) as covered_from,
           least(p.covered_to, l.effective_end, nullif(f.until_day, 'infinity') - 1) as covered_end,
           case when f.site_id is null then coalesce(x.ids, array[p.place_id])
                else f.site_id || x.ids[array_position(x.ids, f.floor_id):] end as ids,
           case when f.site_id is null then x.names else f.name || x.names[array_position(x.ids, f.floor_id):] end as names,
           x.spot, l.premises, l.supplier_id
      from public.premises_leases l
      join public.lease_places p on p.lease_id = l.id
      cross join lateral public.lease_place_spot(p.workspace_id, p.kind, p.place_id) x
      left join floors f on f.floor_id = any(x.ids)
     where l.workspace_id = p_lease.workspace_id
       and (l.id = p_lease.id or l.status in ('active', 'notice_given') or (l.status = 'ended' and l.effective_end >= p_from))
       -- a place from after the day its lease ends is never covered
       and p.covered_from <= coalesce(least(p.covered_to, l.effective_end), 'infinity')
       and greatest(p.covered_from, f.from_day)
           <= coalesce(least(p.covered_to, l.effective_end, nullif(f.until_day, 'infinity') - 1), 'infinity')
  )
  select a.lease_id = b.lease_id as own, a.place_id = b.place_id as same, b.place_id = any(a.ids) as inside,
         coalesce(nullif(a.names[cardinality(a.names)], ''), a.kind) as place_name,
         coalesce(nullif(b.names[cardinality(b.names)], ''), b.kind) as other_name,
         jsonb_build_object('kind', a.kind, 'id', a.place_id, 'name', a.names[cardinality(a.names)], 'path', coalesce(to_jsonb(a.names), '[]')) as place,
         jsonb_build_object('kind', b.kind, 'id', b.place_id, 'name', b.names[cardinality(b.names)], 'path', coalesce(to_jsonb(b.names), '[]')) as other,
         b.lease_id, b.premises, s.name as supplier_name,
         greatest(a.covered_from, b.covered_from) as both_from, least(a.covered_end, b.covered_end) as both_to
    into c
    from covered a
    join covered b on b.id <> a.id and a.covered_from <= coalesce(b.covered_end, 'infinity') and b.covered_from <= coalesce(a.covered_end, 'infinity')
     and (p_from is null or coalesce(least(a.covered_end, b.covered_end), 'infinity') >= p_from)
     -- within the lease the inner place is named first; the place of another lease may be on either side
     and (b.place_id = any(a.ids) or (b.lease_id <> a.lease_id and a.place_id = any(b.ids)))
    left join public.suppliers s on s.id = b.supplier_id
   where a.lease_id = p_lease.id
   order by a.lease_id <> b.lease_id, a.spot collate "C", b.spot collate "C", a.covered_from, b.covered_from
   limit 1;
  if not found then return; end if;

  if c.own then
    perform public.refuse('DKG11', jsonb_build_object('field', 'places', 'reason', case when c.same then 'twice' else 'part_of' end,
        'place', c.place, 'other', c.other),
      case when c.same then format('%s is named twice for the same time', c.place_name) else format('%s is part of %s', c.place_name, c.other_name) end);
  end if;
  perform public.refuse('DKG11', jsonb_build_object('field', 'places', 'reason', 'covered', 'place', c.place, 'other', c.other,
      'lease', jsonb_build_object('id', c.lease_id, 'premises', c.premises, 'supplier_name', c.supplier_name), 'from', c.both_from, 'to', c.both_to),
    case when c.same then format('%s is already covered by the lease "%s"', c.place_name, c.premises)
         when c.inside then format('%s is part of %s, which the lease "%s" covers already', c.place_name, c.other_name, c.premises)
         else format('%s is part of %s, and the lease "%s" covers it already', c.other_name, c.place_name, c.premises) end);
end;
$fn$;
revoke execute on function public.lease_places_check(public.premises_leases, date) from public, anon, authenticated;

-- Refuses the new sites of floors that bring a place under two leases on any day from p_from on; without a day, on any day of
-- the leases that run.
create function public.lease_floors_check(p_workspace_id uuid, p_levels uuid[], p_from date default null)
returns void language plpgsql security definer set search_path = 'public' as $fn$
declare l public.premises_leases;
begin
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  for l in
    select x.* from public.premises_leases x
     where x.workspace_id = p_workspace_id
       and (x.status in ('active', 'notice_given') or (x.status = 'ended' and x.effective_end >= p_from))
       and exists (select 1 from public.lease_places p
                    cross join lateral public.lease_place_spot(p.workspace_id, p.kind, p.place_id) s
                    where p.lease_id = x.id and s.ids && p_levels)
     order by x.starts_on, x.id loop
    begin
      perform public.lease_places_check(l, p_from);
    exception when sqlstate 'DKG11' then
      if public.has_permission(p_workspace_id, 'viewFinances') or public.has_permission(p_workspace_id, 'manageLease') then raise; end if;
      -- the refusal names the other lease and its lessor, which this person does not read
      perform public.refuse('DKG11', '{"field": "site_id", "reason": "covered"}'::jsonb,
        'this floor cannot belong to that site while a lease runs; ask somebody who reads the leases');
    end;
  end loop;
end;
$fn$;
revoke execute on function public.lease_floors_check(uuid, uuid[], date) from public, anon, authenticated;

-- A floor that changes its site today, or the floors of the default site when another one becomes it. A move dated back is
-- checked by set_level_site from its own day on.
create or replace function public.lease_floor_moved()
returns trigger language plpgsql security definer set search_path = 'public' as $fn$
begin
  perform public.lease_floors_check(new.workspace_id, case when tg_table_name = 'levels' then array[new.id]
    else array(select v.id from public.levels v where v.workspace_id = new.workspace_id and v.site_id is null) end,
    public.workspace_today(new.workspace_id));
  return null;
end;
$fn$;
revoke execute on function public.lease_floor_moved() from public, anon, authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1460);
