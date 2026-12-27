-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two columns and one new read; an app of the last release sends no link, which leaves it as it is, and shows a class room in
-- a meeting room with the place it reads)
--
-- A room is one place for all that is done with it.
--
--   * place_path, internal: the ids and the names from the site down to a place. lease_place_spot, purchase_resource_site and
--     reservation_site go up by place_chain and answer as before.
--   * A class room may be a meeting room, which the plan keeps as a seat of the kind room. The guards between classes and
--     bookings judge every kind of place already. A chair and a parking space stay refused. The kind of a seat never changes
--     (seats_resource_guard), so a class room never finds itself on a chair.
--   * A storage place says where it stands: a place of the plan, or a site for one that is in no other. It is a word about the
--     address: no stock, transfer, selling place or right follows it. stock_places_standing_v1 reads it.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- ── one way up ──────────────────────────────────────────────────────────────────────────────────────────

-- A place of this business with all it is part of, from its site (depth 0) down to itself. A floor that says no site belongs to
-- the default site. No row for a place the business does not have. The answer is the plan as it is, whatever p_day says: the
-- plan keeps no earlier state, and the callers name their day already.
create function public.place_path(p_workspace_id uuid, p_kind text, p_id uuid, p_day date)
returns table (depth int, kind text, id uuid, name text) language sql stable security definer set search_path = '' as $fn$
  with named as (
    select c.depth, c.kind, c.id, coalesce(l.name, o.name, d.name, s.name) as name, l.site_id
      from public.place_chain(p_kind, p_id) c
      left join public.levels l on c.kind = 'level' and l.id = c.id and l.workspace_id = p_workspace_id
      left join public.offices o on c.kind = 'office' and o.id = c.id and o.workspace_id = p_workspace_id
      left join public.desks d on c.kind = 'desk' and d.id = c.id and d.workspace_id = p_workspace_id
      left join public.seats s on c.kind = 'seat' and s.id = c.id and s.workspace_id = p_workspace_id
  )
  select 0, 'site', t.id, t.name
    from public.sites t
   where t.workspace_id = p_workspace_id
     and t.id = case when p_kind = 'site' then p_id
                     else (select coalesce(n.site_id, (public.default_site(p_workspace_id)).id) from named n
                            where n.kind = 'level' and n.name is not null) end
  union all
  select n.depth, n.kind, n.id, n.name from named n where n.name is not null
  order by 1
$fn$;
revoke execute on function public.place_path(uuid, text, uuid, date) from public, anon, authenticated;

-- Where a place of this business is on the plan: the ids and the names of place_path, and a text that sorts places in the order
-- of the plan (rooms, tables and seats as they are read on it, row by row). All three are null for a place the business does not
-- have.
create or replace function public.lease_place_spot(p_workspace_id uuid, p_kind text, p_id uuid, out ids uuid[], out names text[], out spot text[])
language sql stable security definer set search_path = '' as $fn$
  select array_agg(p.id order by p.depth), array_agg(p.name order by p.depth), array_agg(r.rank || p.id::text order by p.depth)
    from public.place_path(p_workspace_id, p_kind, p_id, null) p
    cross join lateral (select case p.kind
      when 'seat' then (select lpad(s.y::text, 10, '0') || lpad(s.x::text, 10, '0') from public.seats s where s.id = p.id)
      when 'desk' then (select lpad(d.y::text, 10, '0') || lpad(d.x::text, 10, '0') from public.desks d where d.id = p.id)
      when 'office' then (select lpad(o.y::text, 10, '0') || lpad(o.x::text, 10, '0') from public.offices o where o.id = p.id)
      -- a sort order may be negative
      when 'level' then (select lpad((l.sort_order + 2147483648)::text, 10, '0') from public.levels l where l.id = p.id)
      else (select case when s.is_default then '0' else '1' end || lpad((s.sort_order + 2147483648)::text, 10, '0') || s.name
              from public.sites s where s.id = p.id) end as rank) r
$fn$;
revoke execute on function public.lease_place_spot(uuid, text, uuid) from public, anon, authenticated;

-- The site the floor of a place names, null where it names none: whoever asks decides what a floor without a site means.
-- restates 0587
create or replace function public.purchase_resource_site(p_workspace_id uuid, p_kind text, p_id uuid)
returns table (found boolean, site_id uuid) language sql stable security definer set search_path = public as $fn$
  select true, l.site_id
    from public.place_chain(p_kind, p_id) c
    join public.levels l on l.id = c.id and l.workspace_id = p_workspace_id
   where c.kind = 'level'
$fn$;
revoke execute on function public.purchase_resource_site(uuid, text, uuid) from public, anon, authenticated;

-- The site the floor of a booking names; no row's worth for a floor that names none.
-- restates 0169
create or replace function public.reservation_site(r public.reservations)
returns public.sites language sql stable security definer set search_path = public as $fn$
  select st
    from public.place_chain(case when r.level_id is not null then 'level' when r.office_id is not null then 'office'
                                 when r.desk_id is not null then 'desk' else 'seat' end,
                            coalesce(r.level_id, r.office_id, r.desk_id, r.seat_id)) c
    join public.levels l on l.id = c.id
    join public.sites st on st.id = l.site_id
   where c.kind = 'level'
$fn$;
revoke execute on function public.reservation_site(public.reservations) from public, anon, authenticated;

-- ── a class room that is a meeting room ─────────────────────────────────────────────────────────────────

alter table public.session_rooms drop constraint if exists session_rooms_place_shape;
alter table public.session_rooms add constraint session_rooms_place_shape
  check ((place_kind is null) = (place_id is null) and (place_kind is null or place_kind in ('seat', 'desk', 'office', 'level')));

-- A class room is a meeting room, a table, a room or a floor of its own business. Whether meeting rooms can be booked is not
-- asked: the class room is only a place.
-- restates 1117
create or replace function public.session_rooms_place_rule()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_ours boolean;
  v_resource text;
begin
  if new.place_id is null then return new; end if;
  if new.place_kind = 'seat' then
    select s.resource_kind into v_resource from public.seats s where s.id = new.place_id and s.workspace_id = new.workspace_id;
    if v_resource <> 'room' then
      -- the seat of these words is one to sit on; the app says it in the reader's language by the detail
      raise exception 'a class room is an office, a table or a level, never a seat' using errcode = 'DKO01', detail = 'place_seat';
    end if;
    v_ours := v_resource is not null;
  else
    v_ours := exists (select 1 from public.place_path(new.workspace_id, new.place_kind, new.place_id, null) p where p.id = new.place_id);
  end if;
  if not v_ours then
    raise exception 'a room is a place of its own business' using errcode = 'DKO01', detail = 'place_unknown';
  end if;
  -- the bookings that meet the room's classes are listed by session_room_place_clashes_v1, never refused here
  return new;
end;
$fn$;
revoke execute on function public.session_rooms_place_rule() from public, anon, authenticated;

-- A place of place_path in one row: its names from the site down, and whether this member sees it. The plan shows a room and its
-- floor to whoever they are open to, and a site to everybody of the business. No row for a place the business does not have.
create function public.place_path_seen(p_workspace_id uuid, p_member_id uuid, p_kind text, p_id uuid, out names jsonb, out seen boolean)
returns setof record language sql stable security definer set search_path = '' as $fn$
  select x.names, public.place_visible_to(p_member_id, x.office_id, x.level_id)
    from (select jsonb_agg(p.name order by p.depth) as names,
                 (array_agg(p.id) filter (where p.kind = 'office'))[1] as office_id,
                 (array_agg(p.id) filter (where p.kind = 'level'))[1] as level_id
            from public.place_path(p_workspace_id, p_kind, p_id, null) p
          having count(*) > 0) x
$fn$;
revoke execute on function public.place_path_seen(uuid, uuid, text, uuid) from public, anon, authenticated;

-- ── where a storage place stands ────────────────────────────────────────────────────────────────────────

alter table public.stock_locations
  -- audience: all row readers
  add column stands_kind text,
  add column stands_id uuid,
  add constraint stock_locations_stands_shape
    check ((stands_kind is null) = (stands_id is null)
           and (stands_kind is null or stands_kind in ('site', 'level', 'office', 'desk', 'seat')));
create index stock_locations_stands on public.stock_locations (stands_id) where stands_id is not null;
comment on column public.stock_locations.stands_kind is
  'where the storage place stands, with stands_id: a place of the plan, or a site; it moves no goods and gives no right';
-- the stamp trigger rebuilds a row from its compiled form; recompile it now that the table has new columns
select public.ensure_system_columns('stock_locations');

-- Keeps where a storage place stands as p_place says it: absent leaves it, null takes it away. A site is only for a storage place
-- that is in no other, and one with a site that is put into another has to give it up in the same save. A new link names a place
-- the caller sees; any other is unknown. A link that stays as it is is not judged.
create function public.stock_location_stand_save(p_workspace_id uuid, p_location_id uuid, p_place jsonb)
returns void language plpgsql security definer set search_path = '' as $fn$
declare
  v_kind text;
  v_id uuid;
  v_old_kind text;
  v_old_id uuid;
  v_parent uuid;
begin
  select l.stands_kind, l.stands_id, l.parent_id into v_old_kind, v_old_id, v_parent
    from public.stock_locations l where l.id = p_location_id and l.workspace_id = p_workspace_id;
  v_kind := v_old_kind;
  v_id := v_old_id;
  if p_place ? 'stands_kind' or p_place ? 'stands_id' then
    v_kind := nullif(p_place ->> 'stands_kind', '');
    v_id := public.stock_config_uuid(p_place, 'stands_id', 'stands_id');
    if v_kind is null and v_id is not null then perform public.stock_config_refuse('stands_kind', 'stands_half'); end if;
    if v_kind is not null and v_id is null then perform public.stock_config_refuse('stands_id', 'stands_half'); end if;
    if v_kind not in ('site', 'level', 'office', 'desk', 'seat') then
      perform public.stock_config_refuse('stands_kind', 'stands_kind_unknown');
    end if;
    if v_id is not null and (v_kind, v_id) is distinct from (v_old_kind, v_old_id) and not exists (
         select 1 from public.place_path_seen(p_workspace_id, (select m.id from public.members m
                  where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active'), v_kind, v_id) p
          where p.seen) then
      perform public.stock_config_refuse('stands_id', 'stands_unknown');
    end if;
  end if;
  if v_kind = 'site' and v_parent is not null then
    perform public.stock_config_refuse('stands_id', 'stands_site_inside');
  end if;
  update public.stock_locations l set stands_kind = v_kind, stands_id = v_id
   where l.id = p_location_id and (v_kind, v_id) is distinct from (v_old_kind, v_old_id);
end;
$fn$;
revoke execute on function public.stock_location_stand_save(uuid, uuid, jsonb) from public, anon, authenticated;

do $patch$
declare v text;
begin
  v := pg_temp.anchor_replace(pg_get_functiondef('public.save_stock_location_v1(uuid, uuid, integer, uuid, jsonb)'::regprocedure),
    $a$  v_result := jsonb_build_object('place_id', v_id, 'revision', v_rev, 'replayed', false);$a$,
    $b$  perform public.stock_location_stand_save(p_workspace_id, v_id, p_place);
  v_result := jsonb_build_object('place_id', v_id, 'revision', v_rev, 'replayed', false);$b$);
  if v is null then raise exception 'save_stock_location_v1 is not as expected' using errcode = 'DKQ05'; end if;
  execute v;
end;
$patch$;

-- Where a storage place stands: its own link, else that of the nearest one around it that has one (given_by). The nearest counts,
-- also when it lies elsewhere than one further out: a floor may move. No row where nobody says it.
create function public.stock_place_stands(p_location_id uuid)
returns table (kind text, id uuid, given_by uuid) language sql stable security definer set search_path = '' as $fn$
  with recursive up as (
    select l.id, l.parent_id, l.stands_kind, l.stands_id, 0 as hops from public.stock_locations l where l.id = p_location_id
    union all
    select p.id, p.parent_id, p.stands_kind, p.stands_id, up.hops + 1
      from up join public.stock_locations p on p.id = up.parent_id
     where up.stands_id is null and up.hops < 1000
  )
  select up.stands_kind, up.stands_id, up.id from up where up.stands_id is not null
$fn$;
revoke execute on function public.stock_place_stands(uuid) from public, anon, authenticated;

-- Every storage place that stands somewhere, for whoever reads the storage places: the place of the plan or the site, its names
-- from the site down, and the storage place that says so, itself or one around it. A storage place names where it stands to
-- whoever sees that place; to others it says hidden, without the kind, the id and the names.
create function public.stock_places_standing_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_me uuid;
begin
  perform public.stock_page_reader(p_workspace_id, 1);
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  return coalesce((
    with stands as materialized (
      select l.id as place_id, s.kind, s.id, s.given_by
        from public.stock_locations l cross join lateral public.stock_place_stands(l.id) s
       where l.workspace_id = p_workspace_id
    ), names as materialized (
      -- each place of the plan is looked up and judged once, however much is kept there
      select d.kind, d.id, x.names, x.seen from (select distinct s.kind, s.id from stands s) d
        cross join lateral public.place_path_seen(p_workspace_id, v_me, d.kind, d.id) x
    )
    select jsonb_agg(jsonb_build_object('place_id', s.place_id, 'given_by', s.given_by)
                     || case when n.seen then jsonb_build_object('kind', s.kind, 'id', s.id, 'names', n.names)
                             else jsonb_build_object('hidden', true) end
                     order by s.place_id)
      from stands s join names n on n.kind = s.kind and n.id = s.id), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.stock_places_standing_v1(uuid) from public, anon;
grant execute on function public.stock_places_standing_v1(uuid) to authenticated;

-- A place of the plan or a site that is deleted takes the links to it along; the storage places stay. Their revision moves on, so
-- an editor that still shows the place says that it changed.
create function public.stock_locations_stand_gone()
returns trigger language plpgsql security definer set search_path = '' as $fn$
begin
  update public.stock_locations l set stands_kind = null, stands_id = null, revision = l.revision + 1
   where l.stands_id = old.id and l.stands_kind = tg_argv[0];
  return null;
end;
$fn$;
revoke execute on function public.stock_locations_stand_gone() from public, anon, authenticated;
create trigger sites_storage_stands after delete on public.sites for each row execute function public.stock_locations_stand_gone('site');
create trigger levels_storage_stands after delete on public.levels for each row execute function public.stock_locations_stand_gone('level');
create trigger offices_storage_stands after delete on public.offices for each row execute function public.stock_locations_stand_gone('office');
create trigger desks_storage_stands after delete on public.desks for each row execute function public.stock_locations_stand_gone('desk');
create trigger seats_storage_stands after delete on public.seats for each row execute function public.stock_locations_stand_gone('seat');

select public.set_deskilo_schema_version(1450);
