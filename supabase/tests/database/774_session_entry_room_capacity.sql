-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4804 item 4 (1179): a timetable entry holds no more places than its room. Saved with more, it is refused naming the
-- room's capacity; at the room's capacity it is kept; a change of its places or of its room is checked again; an entry
-- written before the rule is still edited in its other fields; an online entry has no room to fit. Rolled back.
begin;
select plan(7);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004804' || lpad(n::text, 4, '0'))::uuid;
$$;
-- a statement as person n; its error with detail and hint, or its value
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text; h text;
begin
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail, h = pg_exception_hint;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '') || coalesce(' @' || nullif(h, ''), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- an entry of [service] by Ana in [room] with [places], saved by the owner (new when [id] is null)
create function pg_temp.save(p_id uuid, p_rev int, p_service int, p_room int, p_places int, p_at text default '10:00') returns text language sql as $$
  select pg_temp.run_as(1, format($s$select public.session_entry_save(%L, %L, %L, %L::jsonb)::text$s$, pg_temp.u(101), p_id, p_rev,
    jsonb_strip_nulls(jsonb_build_object('service_id', pg_temp.u(p_service), 'practitioner_id', pg_temp.u(501),
      'room_id', case when p_room is not null then pg_temp.u(p_room) end, 'weekday', 3, 'starts_local', p_at,
      'duration_minutes', 60, 'capacity', p_places, 'valid_from', '2030-01-01', 'valid_until', '2030-01-31'))))
$$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'capacity4804-1@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Studio capacity', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "sessions": true, "sessionNotices": false}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 1500, 60, 'class', 12, 'on_site'),
  (pg_temp.u(302), pg_temp.u(101), 'Yoga online', 1500, 60, 'class', 30, 'online');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio', 'yoga', 10),
  (pg_temp.u(402), pg_temp.u(101), 'Cabin', 'massage', 1);
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(501), pg_temp.u(101), 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(501), pg_temp.u(302));

select is(pg_temp.save(null, null, 301, 401, 30), 'ERR DKO01 room_too_small @10', 'thirty places in a room of ten are refused, naming the ten');
select set_config('t.e', pg_temp.save(null, null, 301, 401, 10), false);
select is((select capacity from public.session_timetable_entries where id = (current_setting('t.e')::jsonb ->> 'entry_id')::uuid), 10,
  'ten places in a room of ten are kept');
select is(pg_temp.save((current_setting('t.e')::jsonb ->> 'entry_id')::uuid, 1, 301, 401, 11), 'ERR DKO01 room_too_small @10',
  'one place more on the kept entry is refused');
select is(pg_temp.save((current_setting('t.e')::jsonb ->> 'entry_id')::uuid, 1, 301, 402, 10), 'ERR DKO01 room_too_small @1',
  'and so is a move of its ten places into the one-person cabin');

-- an entry written before the rule, with more places than its room, still takes a change of time
alter table public.session_timetable_entries disable trigger session_entry_room_capacity;
insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, weekday, starts_local,
  duration_minutes, capacity, valid_from, valid_until) values
  (pg_temp.u(702), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401), 5, '18:00', 60, 12, '2030-01-01', '2030-01-31');
alter table public.session_timetable_entries enable trigger session_entry_room_capacity;
select is(pg_temp.save(pg_temp.u(702), 1, 301, 401, 12, '19:00')::jsonb ->> 'revision', '2',
  'an older entry of twelve places in the room of ten is moved to 19:00 without being refused');
select is(pg_temp.save(pg_temp.u(702), 2, 301, 401, 13, '19:00'), 'ERR DKO01 room_too_small @10',
  'but its places raised are checked');

select is(pg_temp.save(null, null, 302, null, 30)::jsonb ->> 'revision', '1', 'an online class of thirty has no room to fit');

select * from finish();
rollback;
