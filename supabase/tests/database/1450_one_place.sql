-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A place is one place for all that is done with it. A class in a meeting room and a booking of that meeting room refuse each
-- other, both ways round, and so do the room and the floor around it; a chair and a parking space are still no class room. The
-- way from a place up to its site is one function, and what read it by hand answers as before over a whole plan. A storage place
-- says where it stands: every refusal of the link, what a shelf takes from the place around it, what goes with a deleted room,
-- and that no stock, transfer or selling place changes by it.
begin;
select plan(81);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0056' || lpad(n::text, 8, '0'))::uuid;
$$;
create function pg_temp.sign_in(n int) returns void language sql as $$
  select set_config('request.jwt.claims', case when n is null then '' else
    jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text end, true);
$$;
-- the statement as this person: its answer, or the code and the reason it was refused with
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $$
declare v text; v_detail text;
begin
  perform pg_temp.sign_in(n);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics v_detail = pg_exception_detail;
    v := 'ERR ' || sqlstate || ' ' || coalesce(case when v_detail like '{%' then v_detail::jsonb ->> 'field' || ' ' || (v_detail::jsonb ->> 'reason') end, v_detail, '');
  end;
  reset role;
  perform pg_temp.sign_in(null);
  return v;
end $$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(i), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'u' || i || '@one-place.test', '', now(), now(), now()
  from generate_series(1, 6) i;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags)
select pg_temp.u(9 + n), 'One place ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'dev',
       '{"services": true, "sessions": true, "stockManagement": true, "meetingRooms": true, "parking": true, "customRoles": true}'::jsonb
  from generate_series(1, 2) n;
-- 1 owns both businesses, 2 reads the stock of the first, 3 is a member without a right; 4 and 5 keep the stock, 4 is one the
-- hired room is open to; 6 reads the stock and manages the sites
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u(20 + i), pg_temp.u(10), pg_temp.u(i), i = 1, i = 1, 'active' from generate_series(1, 6) i;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
values (pg_temp.u(29), pg_temp.u(11), pg_temp.u(1), true, true, 'active');
do $seed$
declare r uuid; x record;
begin
  for x in select * from (values (2, array['viewStock']), (4, array['viewStock', 'manageStock']), (5, array['viewStock', 'manageStock']),
                                 (6, array['viewStock', 'manageSites'])) v(who, rights) loop
    insert into public.workspace_roles (workspace_id, key, permissions) values (pg_temp.u(10), 'stock' || x.who, x.rights) returning id into r;
    insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(10), r, pg_temp.u(20 + x.who));
  end loop;
  if (public.default_site(pg_temp.u(10))).id is null then
    insert into public.sites (workspace_id, name, is_default) values (pg_temp.u(10), 'Main', true);
  end if;
  update public.sites set name = 'Main' where id = (public.default_site(pg_temp.u(10))).id;
  perform set_config('t.main', (public.default_site(pg_temp.u(10))).id::text, true);
end $seed$;

-- Quai: Ground > Studio > Table (chair 71, meeting room 72), Office > Desk (chair 73); Yard (parking) > Bay > slot 74
-- Loft names no site: Attic > Bench > chair 75; 39 to 79 is the plan of the other business
insert into public.sites (id, workspace_id, name, is_default) values
  (pg_temp.u(31), pg_temp.u(10), 'Quai', false), (pg_temp.u(39), pg_temp.u(11), 'Abroad', false);
insert into public.levels (id, workspace_id, name, site_id) values
  (pg_temp.u(41), pg_temp.u(10), 'Ground', pg_temp.u(31)), (pg_temp.u(42), pg_temp.u(10), 'Loft', null),
  (pg_temp.u(49), pg_temp.u(11), 'Far', pg_temp.u(39));
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h, area_kind) values
  (pg_temp.u(51), pg_temp.u(10), pg_temp.u(41), 'Studio', 0, 0, 10, 10, 'workspace'),
  (pg_temp.u(52), pg_temp.u(10), pg_temp.u(41), 'Office', 20, 0, 10, 10, 'workspace'),
  (pg_temp.u(53), pg_temp.u(10), pg_temp.u(41), 'Yard', 40, 0, 10, 10, 'parking'),
  (pg_temp.u(54), pg_temp.u(10), pg_temp.u(42), 'Attic', 0, 0, 10, 10, 'workspace'),
  (pg_temp.u(59), pg_temp.u(11), pg_temp.u(49), 'Far room', 0, 0, 10, 10, 'workspace');
insert into public.desks (id, workspace_id, office_id, name, x, y, w, h) values
  (pg_temp.u(61), pg_temp.u(10), pg_temp.u(51), 'Table', 1, 1, 4, 2), (pg_temp.u(62), pg_temp.u(10), pg_temp.u(52), 'Desk', 21, 1, 4, 2),
  (pg_temp.u(63), pg_temp.u(10), pg_temp.u(53), 'Bay', 41, 1, 4, 2), (pg_temp.u(64), pg_temp.u(10), pg_temp.u(54), 'Bench', 1, 1, 4, 2),
  (pg_temp.u(69), pg_temp.u(11), pg_temp.u(59), 'Far table', 1, 1, 4, 2);
insert into public.seats (id, workspace_id, desk_id, name, x, y, resource_kind, parking_kind) values
  (pg_temp.u(71), pg_temp.u(10), pg_temp.u(61), 'Chair', 1, 1, 'seat', null), (pg_temp.u(72), pg_temp.u(10), pg_temp.u(61), 'Meeting', 3, 1, 'room', null),
  (pg_temp.u(73), pg_temp.u(10), pg_temp.u(62), 'Next door', 21, 1, 'seat', null), (pg_temp.u(74), pg_temp.u(10), pg_temp.u(63), 'Slot', 41, 1, 'parking', 'standard'),
  (pg_temp.u(75), pg_temp.u(10), pg_temp.u(64), 'High', 1, 1, 'seat', null), (pg_temp.u(79), pg_temp.u(11), pg_temp.u(69), 'Far meeting', 1, 1, 'room', null);

-- Annexe is a floor of somebody else at Quai; its room Hired is open to member 4 alone
insert into public.levels (id, workspace_id, name, site_id, kind) values (pg_temp.u(44), pg_temp.u(10), 'Annexe', pg_temp.u(31), 'external');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values (pg_temp.u(55), pg_temp.u(10), pg_temp.u(44), 'Hired', 0, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, name, x, y, w, h) values (pg_temp.u(65), pg_temp.u(10), pg_temp.u(55), 'Hired table', 1, 1, 4, 2);
insert into public.suppliers (id, workspace_id, supplier_number, name, status) values (pg_temp.u(95), pg_temp.u(10), '1', 'Lessor', 'active');
insert into public.room_rentals (id, workspace_id, office_id, supplier_id, available_from, currency, status)
values (pg_temp.u(96), pg_temp.u(10), pg_temp.u(55), pg_temp.u(95), public.workspace_today(pg_temp.u(10)) - 30, 'EUR', 'active');
insert into public.room_rental_audience (workspace_id, rental_id, member_id) values (pg_temp.u(10), pg_temp.u(96), pg_temp.u(24));

-- ── a class room that is a meeting room ─────────────────────────────────────────────────────────────────
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery)
values (pg_temp.u(81), pg_temp.u(10), 'Yoga', 1500, 60, 'class', 12, 'on_site');
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(82), pg_temp.u(10), 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values (pg_temp.u(10), pg_temp.u(82), pg_temp.u(81));

create function pg_temp.room(n int, p_seat int) returns text language plpgsql as $$
declare v_detail text;
begin
  insert into public.session_rooms (id, workspace_id, name, capacity, place_kind, place_id)
  values (pg_temp.u(n), pg_temp.u(10), 'Room ' || n, 6, 'seat', pg_temp.u(p_seat));
  return 'ok';
exception when others then
  get stacked diagnostics v_detail = pg_exception_detail;
  return sqlstate || ' ' || v_detail;
end $$;
-- hours of tomorrow
create function pg_temp.at(h int) returns timestamptz language sql stable as $$
  select date_trunc('day', now()) + interval '1 day' + make_interval(hours => h);
$$;
create function pg_temp.book(p_kind text, n int, h int) returns text language plpgsql as $$
declare v_detail text;
begin
  execute format('insert into public.reservations (workspace_id, member_id, %I, starts_at, ends_at) values ($1, $2, $3, $4, $5)', p_kind || '_id')
    using pg_temp.u(10), pg_temp.u(23), pg_temp.u(n), pg_temp.at(h), pg_temp.at(h + 1);
  return 'ok';
exception when others then
  get stacked diagnostics v_detail = pg_exception_detail;
  return sqlstate || ' ' || v_detail;
end $$;
create function pg_temp.class_at(h int) returns text language plpgsql as $$
declare v_detail text;
begin
  insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, buffer_before_minutes,
                               buffer_after_minutes, capacity, origin, state)
  values (pg_temp.u(10), pg_temp.u(81), pg_temp.u(82), pg_temp.u(91), pg_temp.at(h), pg_temp.at(h + 1), 0, 0, 6, 'single', 'scheduled');
  return 'ok';
exception when others then
  get stacked diagnostics v_detail = pg_exception_detail;
  return sqlstate || ' ' || v_detail;
end $$;

select is(pg_temp.room(91, 72), 'ok', 'a class room may be a meeting room of the plan');
select is(pg_temp.room(92, 71), 'DKO01 place_seat', 'a chair is still no class room');
select is(pg_temp.room(92, 74), 'DKO01 place_seat', 'a parking space is no class room');
select is(pg_temp.room(92, 79), 'DKO01 place_unknown', 'a meeting room of another business is no class room');
select is(pg_temp.class_at(8), 'ok', 'a class stands in the meeting room');
select is(pg_temp.book('seat', 72, 8), 'DKK37 place_holds_class', 'the meeting room is not booked while the class is in it');
select is(pg_temp.book('desk', 61, 8), 'DKK37 place_holds_class', 'nor the table it is drawn on');
select is(pg_temp.book('office', 51, 8), 'DKK37 place_holds_class', 'nor the room around it');
select is(pg_temp.book('level', 41, 8), 'DKK37 place_holds_class', 'nor the floor');
select is(pg_temp.book('seat', 71, 8), 'ok', 'the chair beside it is booked as ever');
select is(pg_temp.book('seat', 72, 10), 'ok', 'the meeting room is booked at another hour');
select is(pg_temp.class_at(10), 'DKO15 room_place_booked', 'no class stands in the booked meeting room');
select is(pg_temp.book('office', 51, 12), 'ok', 'the room around it is booked');
select is(pg_temp.class_at(12), 'DKO15 room_place_booked', 'and then no class stands in the meeting room');
select is(pg_temp.book('level', 41, 14), 'ok', 'the floor is booked');
select is(pg_temp.class_at(14), 'DKO15 room_place_booked', 'and then neither');
select throws_ok(format('update public.seats set resource_kind = %L where id = %L', k, pg_temp.u(72)), 'P0001',
                 'the kind of a resource cannot change', 'the meeting room does not become a ' || k)
  from unnest(array['seat', 'parking']) k;
update public.workspaces set feature_flags = feature_flags || '{"meetingRooms": false}' where id = pg_temp.u(10);
select is(pg_temp.class_at(16), 'ok', 'a class stands there while the booking of meeting rooms is off');
update public.workspaces set feature_flags = feature_flags || '{"meetingRooms": true}' where id = pg_temp.u(10);
select is((select count(*)::int from public.lease_places_standing(pg_temp.u(10), array['office'], array[pg_temp.u(51)], pg_temp.at(0), pg_temp.at(24)) x
            where x.what = 'class'), 2, 'what stands on a leased place names the classes of the meeting room');

-- ── one way up ──────────────────────────────────────────────────────────────────────────────────────────
create function pg_temp.path(p_ws int, p_kind text, p_id uuid) returns text language sql as $$
  select string_agg(depth || ' ' || kind || ' ' || name, ' > ' order by depth) from public.place_path(pg_temp.u(p_ws), p_kind, p_id, null);
$$;
select is(pg_temp.path(10, 'seat', pg_temp.u(72)), '0 site Quai > 1 level Ground > 2 office Studio > 3 desk Table > 4 seat Meeting', 'a seat');
select is(pg_temp.path(10, 'desk', pg_temp.u(61)), '0 site Quai > 1 level Ground > 2 office Studio > 3 desk Table', 'a table');
select is(pg_temp.path(10, 'office', pg_temp.u(51)), '0 site Quai > 1 level Ground > 2 office Studio', 'a room');
select is(pg_temp.path(10, 'level', pg_temp.u(41)), '0 site Quai > 1 level Ground', 'a floor');
select is(pg_temp.path(10, 'site', pg_temp.u(31)), '0 site Quai', 'a site');
select is(pg_temp.path(10, 'office', pg_temp.u(54)), '0 site Main > 1 level Loft > 2 office Attic', 'a floor without a site belongs to the default one');
select is(pg_temp.path(10, 'seat', pg_temp.u(79)), null, 'a seat of another business gives no row');
select is(pg_temp.path(10, 'site', pg_temp.u(39)), null, 'nor does its site');
select is(pg_temp.path(10, 'office', pg_temp.u(99)), null, 'nor a place that is gone');
select is(pg_temp.path(10, 'shelf', pg_temp.u(51)), null, 'nor a kind the plan does not have');
select is((select array_agg(id order by depth) from public.place_path(pg_temp.u(10), 'office', pg_temp.u(51), public.workspace_today(pg_temp.u(10)) + 400)),
          array[pg_temp.u(31), pg_temp.u(41), pg_temp.u(51)], 'every day gives the plan as it is');
select ok(not has_function_privilege('authenticated', 'public.place_path(uuid, text, uuid, date)', 'execute'), 'the app does not call it');

-- the three as they were written before, over every place of both businesses, asked by both
create FUNCTION pg_temp.old_lease_place_spot(p_workspace_id uuid, p_kind text, p_id uuid, OUT ids uuid[], OUT names text[], OUT spot text[])
 RETURNS record
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_kind text := p_kind;
  v_at uuid := p_id;
  v_name text;
  v_rank text;
  v_up uuid;
begin
  while v_at is not null loop
    case v_kind
      when 'seat' then
        select s.name, lpad(s.y::text, 10, '0') || lpad(s.x::text, 10, '0'), s.desk_id into v_name, v_rank, v_up
          from public.seats s where s.id = v_at and s.workspace_id = p_workspace_id;
      when 'desk' then
        select d.name, lpad(d.y::text, 10, '0') || lpad(d.x::text, 10, '0'), d.office_id into v_name, v_rank, v_up
          from public.desks d where d.id = v_at and d.workspace_id = p_workspace_id;
      when 'office' then
        select o.name, lpad(o.y::text, 10, '0') || lpad(o.x::text, 10, '0'), o.level_id into v_name, v_rank, v_up
          from public.offices o where o.id = v_at and o.workspace_id = p_workspace_id;
      when 'level' then
        -- a sort order may be negative
        select l.name, lpad((l.sort_order + 2147483648)::text, 10, '0'), coalesce(l.site_id, (public.default_site(p_workspace_id)).id)
          into v_name, v_rank, v_up from public.levels l where l.id = v_at and l.workspace_id = p_workspace_id;
      when 'site' then
        select s.name, case when s.is_default then '0' else '1' end || lpad((s.sort_order + 2147483648)::text, 10, '0') || s.name, null
          into v_name, v_rank, v_up from public.sites s where s.id = v_at and s.workspace_id = p_workspace_id;
      else
        return;
    end case;
    if v_name is null then return; end if;
    ids := v_at || ids;
    names := v_name || names;
    spot := (v_rank || v_at::text) || spot;
    v_at := v_up;
    v_kind := case v_kind when 'seat' then 'desk' when 'desk' then 'office' when 'office' then 'level' else 'site' end;
  end loop;
end;
$function$;
create FUNCTION pg_temp.old_purchase_resource_site(p_workspace_id uuid, p_kind text, p_id uuid)
 RETURNS TABLE(found boolean, site_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select true, x.site_id from (
    select lv.site_id from public.levels lv
     where p_kind = 'level' and lv.id = p_id and lv.workspace_id = p_workspace_id
    union all
    select lv.site_id from public.offices o join public.levels lv on lv.id = o.level_id
     where p_kind = 'office' and o.id = p_id and o.workspace_id = p_workspace_id
    union all
    select lv.site_id from public.desks d join public.offices o on o.id = d.office_id
      join public.levels lv on lv.id = o.level_id
     where p_kind = 'desk' and d.id = p_id and d.workspace_id = p_workspace_id
    union all
    select lv.site_id from public.seats s join public.desks d on d.id = s.desk_id
      join public.offices o on o.id = d.office_id join public.levels lv on lv.id = o.level_id
     where p_kind = 'seat' and s.id = p_id and s.workspace_id = p_workspace_id
  ) x
  limit 1;
$function$;
create FUNCTION pg_temp.old_reservation_site(r reservations)
 RETURNS sites
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select st from public.sites st
   where st.id = coalesce(
     (select l.site_id from public.levels l where l.id = r.level_id),
     (select l.site_id from public.offices o join public.levels l on l.id = o.level_id where o.id = r.office_id),
     (select l.site_id from public.desks d join public.offices o on o.id = d.office_id join public.levels l on l.id = o.level_id where d.id = r.desk_id),
     (select l.site_id from public.seats s join public.desks d on d.id = s.desk_id join public.offices o on o.id = d.office_id join public.levels l on l.id = o.level_id where s.id = r.seat_id));
$function$;
create temp table every_place as
  select w.id as ws, k.kind, k.id from (values (pg_temp.u(10)), (pg_temp.u(11))) w(id) cross join (
    select 'site' as kind, id from public.sites union all select 'level', id from public.levels union all select 'office', id from public.offices
    union all select 'desk', id from public.desks union all select 'seat', id from public.seats
    union all select k, pg_temp.u(99) from unnest(array['site', 'level', 'office', 'desk', 'seat', 'shelf']) k) k;
select is((select count(*)::int from every_place e where (select x from public.lease_place_spot(e.ws, e.kind, e.id) x)
            is distinct from (select x from pg_temp.old_lease_place_spot(e.ws, e.kind, e.id) x)), 0, 'lease_place_spot answers as before');
select is((select count(*)::int from every_place e
            where (select array_agg(x::text) from public.purchase_resource_site(e.ws, e.kind, e.id) x)
            is distinct from (select array_agg(x::text) from pg_temp.old_purchase_resource_site(e.ws, e.kind, e.id) x)), 0,
          'purchase_resource_site answers as before');
select results_eq(format('select * from public.purchase_resource_site(%L, %L, %L)', pg_temp.u(10), 'seat', pg_temp.u(75)),
                  'values (true, null::uuid)', 'a floor without a site is found, and names none');
select is((select count(*)::int from every_place e
             cross join lateral (select jsonb_populate_record(null::public.reservations, jsonb_build_object('workspace_id', e.ws, e.kind || '_id', e.id)) as r) b
            where e.kind in ('level', 'office', 'desk', 'seat')
              and (public.reservation_site(b.r)).id is distinct from (pg_temp.old_reservation_site(b.r)).id), 0, 'reservation_site answers as before');
select is((public.reservation_site(jsonb_populate_record(null::public.reservations, jsonb_build_object('seat_id', pg_temp.u(72))))).name, 'Quai',
          'a booked meeting room lies at its site');

-- ── where a storage place stands ────────────────────────────────────────────────────────────────────────
insert into public.stock_locations (id, workspace_id, parent_id, kind, code, name) values
  (pg_temp.u(101), pg_temp.u(10), null, 'site', 'S', 'Shop'), (pg_temp.u(102), pg_temp.u(10), pg_temp.u(101), 'zone', 'Z', 'Cupboard'),
  (pg_temp.u(103), pg_temp.u(10), pg_temp.u(102), 'aisle', 'A', 'Shelf'), (pg_temp.u(109), pg_temp.u(11), null, 'site', 'S', 'Far shop');
create sequence pg_temp.req start 1000;
-- one save of the link by this person: "ok", or how it was refused
create function pg_temp.link(p_who int, n int, p_place jsonb) returns text language plpgsql as $$
declare v text;
begin
  v := pg_temp.run_as(p_who, format('select public.save_stock_location_v1(%L, %L, %s, %L, %L::jsonb)::text', pg_temp.u(10), pg_temp.u(n),
         (select revision from public.stock_locations where id = pg_temp.u(n)), pg_temp.u(nextval('pg_temp.req')::int), p_place));
  return case when v like 'ERR%' then v else 'ok' end;
end $$;
create function pg_temp.stands(p_kind text, n int) returns jsonb language sql as $$
  select jsonb_build_object('stands_kind', p_kind, 'stands_id', pg_temp.u(n));
$$;
create function pg_temp.kept(n int) returns text language sql as $$
  select stands_kind || ' ' || right(stands_id::text, 2) from public.stock_locations where id = pg_temp.u(n);
$$;
create temp table before_links as
  select (select jsonb_agg(b order by b::text) from public.stock_balances b) as balances,
         (select jsonb_agg(m order by m::text) from public.stock_movements m) as movements,
         (select jsonb_agg(t order by t::text) from public.counter_tills t) as tills;

select is(pg_temp.link(1, 102, pg_temp.stands('office', 51)), 'ok', 'a cupboard stands in a room of the plan');
select is(pg_temp.kept(102), 'office 51', 'and keeps it');
select is(pg_temp.link(1, 102, '{"name": "Big cupboard"}'), 'ok', 'a save that does not name the link');
select is(pg_temp.kept(102), 'office 51', 'leaves it');
select is(pg_temp.link(1, 101, pg_temp.stands('site', 31)), 'ok', 'a root stands at a site');
select is(pg_temp.link(1, 102, pg_temp.stands('site', 31)), 'ERR DKG11 stands_id stands_site_inside', 'a place inside another does not');
select is(pg_temp.link(1, 102, pg_temp.stands('office', 59)), 'ERR DKG11 stands_id stands_unknown', 'nor in a room of another business');
select is(pg_temp.link(1, 101, pg_temp.stands('site', 39)), 'ERR DKG11 stands_id stands_unknown', 'nor at its site');
select is(pg_temp.link(1, 102, pg_temp.stands('desk', 51)), 'ERR DKG11 stands_id stands_unknown', 'a room is no table');
select is(pg_temp.link(1, 102, pg_temp.stands('shelf', 51)), 'ERR DKG11 stands_kind stands_kind_unknown', 'a kind the plan does not have');
select is(pg_temp.link(1, 102, jsonb_build_object('stands_id', pg_temp.u(51))), 'ERR DKG11 stands_kind stands_half', 'a place without its kind');
select is(pg_temp.link(1, 102, '{"stands_kind": "office", "stands_id": null}'), 'ERR DKG11 stands_id stands_half', 'a kind without its place');
select is(pg_temp.link(2, 102, pg_temp.stands('office', 52)) like 'ERR DKN01%', true, 'who only reads the stock links nothing');
select is((select count(*)::int from public.stock_locations where stands_id is not null), 2, 'a refused link leaves nothing behind');

-- the answer for one storage place, as this person reads it
create function pg_temp.reads(p_who int, n int) returns text language sql as $$
  select pg_temp.run_as(p_who, format(
    'select (x ->> ''kind'') || '' '' || (x ->> ''names'') || '' '' || right(x ->> ''given_by'', 3) from jsonb_array_elements(public.stock_places_standing_v1(%L)) x where x ->> ''place_id'' = %L',
    pg_temp.u(10), pg_temp.u(n)));
$$;
select is(pg_temp.reads(2, 103), 'office ["Quai", "Ground", "Studio"] 102', 'a shelf in the cupboard takes the place of the cupboard');
select is(pg_temp.link(1, 103, pg_temp.stands('seat', 75)), 'ok', 'a shelf may stand elsewhere than the cupboard');
select is(pg_temp.reads(2, 103), 'seat ["Main", "Loft", "Attic", "Bench", "High"] 103', 'and then its own link counts');
select is(pg_temp.reads(2, 101), 'site ["Quai"] 101', 'the root names its site');
select is(pg_temp.reads(3, 102) like 'ERR DKN01%', true, 'who may not read the storage places does not read where they stand');
select is(pg_temp.link(1, 103, '{"stands_kind": null, "stands_id": null}'), 'ok', 'the link is taken away');
select is(pg_temp.reads(2, 103), 'office ["Quai", "Ground", "Studio"] 102', 'and the shelf takes the place around it again');

select is((select (b.balances, b.movements, b.tills) is not distinct from
                  ((select jsonb_agg(x order by x::text) from public.stock_balances x), (select jsonb_agg(x order by x::text) from public.stock_movements x),
                   (select jsonb_agg(x order by x::text) from public.counter_tills x)) from before_links b), true, 'no stock, no transfer and no selling place changed');

-- a storage place names where it stands to whoever sees that place
insert into public.stock_locations (id, workspace_id, parent_id, kind, code, name) values
  (pg_temp.u(104), pg_temp.u(10), pg_temp.u(101), 'zone', 'H', 'Niche'), (pg_temp.u(105), pg_temp.u(10), pg_temp.u(104), 'aisle', 'I', 'Inner'),
  (pg_temp.u(106), pg_temp.u(10), pg_temp.u(101), 'zone', 'F', 'Rack'), (pg_temp.u(107), pg_temp.u(10), pg_temp.u(101), 'zone', 'T', 'Drawer');
select is(array[pg_temp.link(1, 104, pg_temp.stands('office', 55)), pg_temp.link(1, 106, pg_temp.stands('level', 44)),
                pg_temp.link(1, 107, pg_temp.stands('desk', 65))], array['ok', 'ok', 'ok'], 'the owner links to the hired room, its floor and its table');
create function pg_temp.standing(p_who int) returns text language sql as $$
  select pg_temp.run_as(p_who, format('select public.stock_places_standing_v1(%L)::text', pg_temp.u(10)));
$$;
create function pg_temp.row_of(p_who int, n int) returns jsonb language sql as $$
  select x from jsonb_array_elements(pg_temp.standing(p_who)::jsonb) x where x ->> 'place_id' = pg_temp.u(n)::text;
$$;
select is(pg_temp.row_of(2, n), jsonb_build_object('place_id', pg_temp.u(n), 'given_by', pg_temp.u(g), 'hidden', true),
          'a member the hired room is not open to reads only that ' || n || ' stands somewhere')
  from (values (104, 104), (105, 104), (106, 106), (107, 107)) v(n, g);
select is(pg_temp.standing(2) ~ ('Hired|Annexe|' || pg_temp.u(55) || '|' || pg_temp.u(44) || '|' || pg_temp.u(65)), false,
          'neither the name nor the id of the hidden places stands anywhere in the answer');
select is(pg_temp.reads(2, 102), 'office ["Quai", "Ground", "Studio"] 102', 'and what is open to all is named beside it');
select is(array[pg_temp.reads(who, 105), pg_temp.reads(who, 106)], array['office ["Quai", "Annexe", "Hired"] 104', 'level ["Quai", "Annexe"] 106'], who_is)
  from (values (4, 'a member the hired room is open to reads its name'), (6, 'and so does one who manages the sites')) v(who, who_is);
select is(pg_temp.link(5, 103, pg_temp.stands(k, n)), 'ERR DKG11 stands_id stands_unknown', 'who does not see the ' || k || ' links nothing to it')
  from (values ('office', 55), ('desk', 65), ('level', 44)) v(k, n);
select is(pg_temp.link(4, 103, pg_temp.stands('office', 55)), 'ok', 'who sees it does');
select is(pg_temp.link(5, 104, '{"name": "Deep niche"}'), 'ok', 'another field of a place with a hidden link is saved');
select is(pg_temp.kept(104), 'office 55', 'and the link stays');
select is(pg_temp.link(5, 104, pg_temp.stands('office', 55)), 'ok', 'a link that stays as it is is not refused');
select is(pg_temp.link(5, 104, pg_temp.stands('office', 51)), 'ok', 'another place may be chosen');
select is(pg_temp.link(5, 104, pg_temp.stands('office', 55)), 'ERR DKG11 stands_id stands_unknown', 'and then the hidden one is as one that does not exist');
select is(pg_temp.link(1, 103, '{"stands_kind": null, "stands_id": null}'), 'ok', 'the shelf says nothing again');

delete from public.offices where id = pg_temp.u(52);
select is(pg_temp.kept(102), 'office 51', 'another room that goes takes nothing with it');
delete from public.reservations where workspace_id = pg_temp.u(10);
delete from public.offices where id = pg_temp.u(51);
select is((select name || ' ' || coalesce(stands_kind, '-') || coalesce(stands_id::text, '-') from public.stock_locations where id = pg_temp.u(102)),
          'Big cupboard --', 'the link goes with the room, the cupboard stays');
select is(pg_temp.reads(2, 103), 'site ["Quai"] 101', 'and what is in it takes the next link around it');

select * from finish();
rollback;
