-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5158 (1204): one place check and one refusal code on every booking path. assert_place_free refuses a blocked seat
-- (DKK07) and a taken parent or child place (DKK26) with the words the paths used before; create_reservation, kiosk_act,
-- create_series, admin_create_reservation_for and update_reservation call it. The same fixtures go through each path:
-- a seat blocked without an end, the seat's desk reserved as a whole (and the time just after it), the office checked
-- in, the level reserved, a cancelled level booking, a booking of another level. Before 1204 an edit and an
-- administrator's booking met a taken parent as the hierarchy guard's 23P01; now as DKK26, like the member's own
-- booking and the kiosk. The hierarchy guard (pgTAP 111) is not touched and stays the authority. Each booking that
-- succeeds is undone at once, so every case starts from the same fixture. Rolled back.
begin;
select plan(26);

create function pg_temp.act_as(p_user uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
end $$;
create function pg_temp.u(p text) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-0000005158' || p)::uuid $$;
create function pg_temp.ws() returns uuid language sql as $$ select current_setting('t.ws')::uuid $$;
create function pg_temp.owner() returns uuid language sql as $$ select current_setting('t.owner')::uuid $$;
-- the n-th hour (UTC) of a day three days ahead; every hour of every day is open in this workspace
create function pg_temp.at(p_hours numeric) returns timestamptz language sql as $$
  select date_trunc('day', now() + interval '3 days') + make_interval(secs => p_hours * 3600) $$;
-- 'booked' (and undone), or the refusal's code and words, as the person the claims name
create function pg_temp.outcome(p_sql text) returns text language plpgsql as $$
begin
  begin
    execute p_sql;
    raise exception 'undo the booking' using errcode = 'ZZ158';
  exception when sqlstate 'ZZ158' then
    return 'booked';
  end;
exception when others then
  return sqlstate || ' ' || sqlerrm;
end $$;
-- the DETAIL of a refusal: which place is taken
create function pg_temp.detail(p_sql text) returns text language plpgsql as $$
declare v_detail text;
begin
  execute p_sql;
  return 'no refusal';
exception when others then
  get stacked diagnostics v_detail = pg_exception_detail;
  return v_detail;
end $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(s), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       s || '@place-check.test', '', now(), now(), now()
  from unnest(array['a1', 'a2', 'a3', 'a4']) s;
-- a1 the owner (who books), a2 and a3 other members (who hold the parents), a4 the kiosk
select pg_temp.act_as(pg_temp.u('a1'));
select set_config('t.ws', public.create_workspace('Place check', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null)::text,
                  true);
reset role;
update public.workspaces
   set booking_rules = booking_rules ||
        '{"open_weekdays":[1,2,3,4,5,6,7],"granularity":"flexible","work_start_minutes":0,"work_end_minutes":1440,"min_duration_minutes":1}',
       feature_flags = feature_flags || '{"kioskMode":true}'
 where id = pg_temp.ws();
select set_config('t.owner', (select id::text from public.members where workspace_id = pg_temp.ws()
                                and user_id = pg_temp.u('a1')), true);
insert into public.members (id, workspace_id, user_id, status, is_admin, is_kiosk) values
  (pg_temp.u('b2'), pg_temp.ws(), pg_temp.u('a2'), 'active', false, false),
  (pg_temp.u('b3'), pg_temp.ws(), pg_temp.u('a3'), 'active', false, false),
  (pg_temp.u('b4'), pg_temp.ws(), pg_temp.u('a4'), 'active', false, true);
insert into public.member_badges (workspace_id, member_id, token_hash)
values (pg_temp.ws(), pg_temp.owner(), public.badge_token_hash('RC2-OWNER'));
-- level L1 > office O1 > desk D1 > seats S1, S2 (S2 blocked from today, without an end); level L2 > office O2
insert into public.levels (id, workspace_id, name) values
  (pg_temp.u('11'), pg_temp.ws(), 'L1'), (pg_temp.u('21'), pg_temp.ws(), 'L2');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u('12'), pg_temp.ws(), pg_temp.u('11'), 'O1', 0, 0, 10, 10),
  (pg_temp.u('22'), pg_temp.ws(), pg_temp.u('21'), 'O2', 0, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h) values
  (pg_temp.u('13'), pg_temp.ws(), pg_temp.u('12'), 1, 1, 4, 2);
insert into public.seats (id, workspace_id, desk_id, x, y, blocked_from) values
  (pg_temp.u('14'), pg_temp.ws(), pg_temp.u('13'), 1, 1, null),
  (pg_temp.u('15'), pg_temp.ws(), pg_temp.u('13'), 2, 1, date_trunc('day', now()));

-- the parents: D1 whole 9-10 (a2), O1 checked in 13-14 (a3), L1 cancelled 15-16 (a2), L2 whole 17-18 (a3),
-- L1 whole 19-20 (a2); a seat on D1 21-22 (a3); the owner's own bookings to move: S1 11-12, S2 22-23
insert into public.reservations (id, workspace_id, member_id, seat_id, desk_id, office_id, level_id, starts_at, ends_at,
                                 status, checked_in_at) values
  (pg_temp.u('31'), pg_temp.ws(), pg_temp.u('b2'), null, pg_temp.u('13'), null, null, pg_temp.at(9), pg_temp.at(10),
   'reserved', null),
  (pg_temp.u('32'), pg_temp.ws(), pg_temp.u('b3'), null, null, pg_temp.u('12'), null, pg_temp.at(13), pg_temp.at(14),
   'checked_in', now()),
  (pg_temp.u('33'), pg_temp.ws(), pg_temp.u('b2'), null, null, null, pg_temp.u('11'), pg_temp.at(15), pg_temp.at(16),
   'reserved', null),
  (pg_temp.u('34'), pg_temp.ws(), pg_temp.u('b3'), null, null, null, pg_temp.u('21'), pg_temp.at(17), pg_temp.at(18),
   'reserved', null),
  (pg_temp.u('35'), pg_temp.ws(), pg_temp.u('b2'), null, null, null, pg_temp.u('11'), pg_temp.at(19), pg_temp.at(20),
   'reserved', null),
  (pg_temp.u('36'), pg_temp.ws(), pg_temp.u('b3'), pg_temp.u('14'), null, null, null, pg_temp.at(21), pg_temp.at(22),
   'reserved', null),
  (pg_temp.u('41'), pg_temp.ws(), pg_temp.owner(), pg_temp.u('14'), null, null, null, pg_temp.at(11), pg_temp.at(12),
   'reserved', null),
  (pg_temp.u('42'), pg_temp.ws(), pg_temp.owner(), pg_temp.u('15'), null, null, null, pg_temp.at(22), pg_temp.at(23),
   'reserved', null);
update public.reservations set status = 'cancelled' where id = pg_temp.u('33');

-- one path each, as the person who uses it: seat, from, to (hours)
create function pg_temp.member_books(p_seat text, p_from numeric, p_to numeric) returns text language plpgsql as $$
declare v text;
begin
  perform pg_temp.act_as(pg_temp.u('a1'));
  v := pg_temp.outcome(format('select public.create_reservation(%L, %L, null, %L, %L)',
         pg_temp.ws(), pg_temp.u(p_seat), pg_temp.at(p_from), pg_temp.at(p_to)));
  reset role;
  return v;
end $$;
create function pg_temp.kiosk_books(p_seat text, p_from numeric, p_to numeric) returns text language plpgsql as $$
declare v text;
begin
  perform pg_temp.act_as(pg_temp.u('a4'));
  v := pg_temp.outcome(format('select public.kiosk_act(%L, %L, %L, %L, %L, %L)',
         pg_temp.ws(), 'RC2-OWNER', 'reserve', pg_temp.u(p_seat), pg_temp.at(p_from), pg_temp.at(p_to)));
  reset role;
  return v;
end $$;
create function pg_temp.admin_books(p_seat text, p_from numeric, p_to numeric) returns text language plpgsql as $$
declare v text;
begin
  perform pg_temp.act_as(pg_temp.u('a1'));
  v := pg_temp.outcome(format('select public.admin_create_reservation_for(%L, %L, %L, %L, %L)',
         pg_temp.ws(), pg_temp.u('b2'), pg_temp.u(p_seat), pg_temp.at(p_from), pg_temp.at(p_to)));
  reset role;
  return v;
end $$;
create function pg_temp.member_moves(p_res text, p_from numeric, p_to numeric) returns text language plpgsql as $$
declare v text;
begin
  perform pg_temp.act_as(pg_temp.u('a1'));
  v := pg_temp.outcome(format('select public.update_reservation(%L, %L, %L)',
         pg_temp.u(p_res), pg_temp.at(p_from), pg_temp.at(p_to)));
  reset role;
  return v;
end $$;
-- a series of two daily instances: what it booked and skipped, as counts
create function pg_temp.series_books(p_seat text, p_from numeric, p_to numeric) returns text language plpgsql as $$
declare v jsonb;
begin
  perform pg_temp.act_as(pg_temp.u('a1'));
  v := public.create_series(pg_temp.ws(), pg_temp.u(p_seat), pg_temp.at(p_from), pg_temp.at(p_to), 'daily',
                            pg_temp.at(p_from) + interval '1 day', null, null, null);
  reset role;
  update public.reservations set status = 'cancelled' where series_id = (v ->> 'series_id')::uuid;
  return 'booked ' || jsonb_array_length(v -> 'booked') || ', skipped ' || jsonb_array_length(v -> 'skipped');
end $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── the seat's desk reserved as a whole: every path, one code ───────────────
select is(pg_temp.member_books('14', 9.5, 10.5), 'DKK26 desk is reserved as a whole in that period',
  'the member''s booking: DKK26');
select is(pg_temp.kiosk_books('14', 9.5, 10.5), 'DKK26 desk is reserved as a whole in that period',
  'the kiosk: DKK26');
select is(pg_temp.admin_books('14', 9.5, 10.5), 'DKK26 desk is reserved as a whole in that period',
  'an administrator''s booking for a member: DKK26 (was the hierarchy guard''s 23P01)');
select is(pg_temp.member_moves('41', 9.5, 10.5), 'DKK26 desk is reserved as a whole in that period',
  'an edit onto the desk''s hours: DKK26 (was 23P01)');
select is(pg_temp.series_books('14', 9.5, 10.5), 'booked 1, skipped 1',
  'a series skips the taken instance and books the free one');

-- ── touching times are free ───────────────────────────────────────────────────
select is(pg_temp.member_books('14', 10, 10.5) || ' ' || pg_temp.admin_books('14', 10, 10.5) || ' '
          || pg_temp.member_moves('41', 10, 11), 'booked booked booked',
  'from the minute the desk''s booking ends the seat is free, on every path');

-- ── the office checked in, the level reserved ────────────────────────────────
select is(pg_temp.member_books('14', 13.5, 14.5), 'DKK26 office is reserved as a whole in that period',
  'a checked-in office takes its seats');
select is(pg_temp.kiosk_books('14', 13.5, 14.5), 'DKK26 office is reserved as a whole in that period',
  'at the kiosk too');
select is(pg_temp.admin_books('14', 13.5, 14.5), 'DKK26 office is reserved as a whole in that period',
  'and for an administrator (was 23P01)');
select is(pg_temp.member_moves('41', 19, 19.5), 'DKK26 level is reserved as a whole in that period',
  'an edit onto a reserved level: DKK26 (was 23P01)');
select is(pg_temp.kiosk_books('14', 19, 19.5), 'DKK26 level is reserved as a whole in that period',
  'the kiosk reads the level through the office');

-- ── a cancelled booking and another level take nothing ──────────────────────
select is(pg_temp.member_books('14', 15, 16) || ' ' || pg_temp.kiosk_books('14', 15, 16) || ' '
          || pg_temp.admin_books('14', 15, 16) || ' ' || pg_temp.member_moves('41', 15, 16),
  'booked booked booked booked', 'a cancelled level booking leaves its seats free');
select is(pg_temp.member_books('14', 17, 18) || ' ' || pg_temp.admin_books('14', 17, 18),
  'booked booked', 'a booking of another level leaves these seats free');

-- ── a seat blocked without an end ─────────────────────────────────────────────
select is(pg_temp.member_books('15', 7, 8), 'DKK07 seat is blocked in that period', 'a blocked seat: DKK07');
select is(pg_temp.kiosk_books('15', 7, 8), 'DKK07 seat is blocked in that period', 'at the kiosk too');
select is(pg_temp.admin_books('15', 7, 8), 'DKK07 seat is blocked in that period', 'and for an administrator');
select is(pg_temp.member_moves('42', 7, 8), 'DKK07 seat is blocked in that period', 'an edit of a blocked seat''s booking');
select is(pg_temp.series_books('15', 7, 8), 'booked 0, skipped 2', 'a series on a blocked seat books nothing');

-- ── the helper itself: a desk's and an office's children, the booking left out ─
select is(pg_temp.outcome(format('select public.assert_place_free(null, %L, null, %L, %L)',
            pg_temp.u('13'), pg_temp.at(21.5), pg_temp.at(22))),
  'DKK26 a seat on this desk is already reserved in that period', 'a desk with a seat taken');
select is(pg_temp.outcome(format('select public.assert_place_free(null, null, %L, %L, %L)',
            pg_temp.u('12'), pg_temp.at(21.5), pg_temp.at(22))),
  'DKK26 a seat in this office is already reserved in that period', 'an office with a seat taken');
select is(pg_temp.outcome(format('select public.assert_place_free(null, null, %L, %L, %L)',
            pg_temp.u('12'), pg_temp.at(9), pg_temp.at(10))),
  'DKK26 a desk in this office is already reserved in that period', 'an office with a desk taken as a whole');
select is(pg_temp.outcome(format('select public.assert_place_free(null, null, %L, %L, %L, %L)',
            pg_temp.u('12'), pg_temp.at(9), pg_temp.at(10), pg_temp.u('31'))),
  'booked', 'the booking left out (an edit of the desk''s own booking) takes nothing');
select is(pg_temp.detail(format('select public.assert_place_free(%L, null, null, %L, %L)',
            pg_temp.u('14'), pg_temp.at(9.5), pg_temp.at(10.5)))::jsonb, '{"taken": "parent"}'::jsonb,
  'a taken parent says so in its DETAIL: the app words it as the hierarchy guard''s refusal');
select is(pg_temp.detail(format('select public.assert_place_free(null, %L, null, %L, %L)',
            pg_temp.u('13'), pg_temp.at(21.5), pg_temp.at(22)))::jsonb, '{"taken": "child"}'::jsonb,
  'a taken child says so too');
select ok(not has_function_privilege('authenticated',
            'public.assert_place_free(uuid,uuid,uuid,timestamp with time zone,timestamp with time zone,uuid)', 'execute')
          and not has_function_privilege('anon',
            'public.assert_place_free(uuid,uuid,uuid,timestamp with time zone,timestamp with time zone,uuid)', 'execute'),
  'assert_place_free is not executable by a signed-in client or an anonymous caller');

-- ── one copy: the five paths call the helper, none repeats the check ─────────
select is((select string_agg(p.proname, ', ' order by p.proname) from pg_proc p
             join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public'
              and p.proname in ('create_reservation', 'kiosk_act', 'create_series', 'admin_create_reservation_for',
                                'update_reservation')
              and p.prosrc ~ 'assert_place_free\('
              and p.prosrc !~ 'as a whole in that period'''
              and p.prosrc !~ 'blocked_from'),
  'admin_create_reservation_for, create_reservation, create_series, kiosk_act, update_reservation',
  'every booking path calls assert_place_free and none keeps its own copy');

select * from finish();
rollback;
