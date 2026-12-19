-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5247 (1204): create_series skips only a date refused for a reason of its own. Its loop names the refusals it skips
-- (a closed day DKK01, the quota DKK02, the open bookings' limit DKK03, a blocked seat DKK07, the member's own booking
-- DKK19, a taken place DKK26, a class DKK37, the exclusion constraints and the hierarchy guard's 23P01) instead of
-- catching every error. A series of three days on one seat: the first free, the second held by another member (the
-- seat's exclusion constraint, 23P01), the third a closure day (DKK01): one booked, two skipped. An error of another
-- kind (a trigger of this test that raises a code no booking rule has) refuses the whole series and writes nothing.
-- An unknown pattern and a place count other than one are refused with DKK41. Rolled back.
begin;
select plan(7);

create function pg_temp.act_as(p_user uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
end $$;
create function pg_temp.u(p text) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-0000005247' || p)::uuid $$;
create function pg_temp.ws() returns uuid language sql as $$ select current_setting('t.ws')::uuid $$;
create function pg_temp.owner() returns uuid language sql as $$ select current_setting('t.owner')::uuid $$;
-- the n-th hour (UTC) of the day three days ahead, plus p_days days; every hour of every day is open in this workspace
create function pg_temp.at(p_hours numeric, p_days int default 0) returns timestamptz language sql as $$
  select date_trunc('day', now() + interval '3 days') + make_interval(days => p_days, secs => p_hours * 3600) $$;
-- a daily series of three days on seat S1, from p_from to p_to (hours), as the owner
create function pg_temp.series(p_from numeric, p_to numeric, p_pattern text default 'daily') returns jsonb
language plpgsql as $$
declare v jsonb;
begin
  perform pg_temp.act_as(pg_temp.u('a1'));
  v := public.create_series(pg_temp.ws(), pg_temp.u('14'), pg_temp.at(p_from), pg_temp.at(p_to), p_pattern,
                            pg_temp.at(p_from, 2), null, null, null);
  reset role;
  return v;
end $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(s), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       s || '@series-refusals.test', '', now(), now(), now()
  from unnest(array['a1', 'a2']) s;
-- a1 the owner (who books the series), a2 another member (who holds the seat on the second day)
select pg_temp.act_as(pg_temp.u('a1'));
select set_config('t.ws', public.create_workspace('Series refusals', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null)::text,
                  true);
reset role;
update public.workspaces
   set booking_rules = booking_rules ||
        '{"open_weekdays":[1,2,3,4,5,6,7],"granularity":"flexible","work_start_minutes":0,"work_end_minutes":1440,"min_duration_minutes":1}'
 where id = pg_temp.ws();
select set_config('t.owner', (select id::text from public.members where workspace_id = pg_temp.ws()
                                and user_id = pg_temp.u('a1')), true);
insert into public.members (id, workspace_id, user_id, status, is_admin, is_kiosk) values
  (pg_temp.u('b2'), pg_temp.ws(), pg_temp.u('a2'), 'active', false, false);
-- level L1 > office O1 > desk D1 > seat S1
insert into public.levels (id, workspace_id, name) values (pg_temp.u('11'), pg_temp.ws(), 'L1');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u('12'), pg_temp.ws(), pg_temp.u('11'), 'O1', 0, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h) values
  (pg_temp.u('13'), pg_temp.ws(), pg_temp.u('12'), 1, 1, 4, 2);
insert into public.seats (id, workspace_id, desk_id, x, y) values
  (pg_temp.u('14'), pg_temp.ws(), pg_temp.u('13'), 1, 1);
-- the second day 9-10: S1 held by a2; the third day: a closure day of the workspace (its local date)
insert into public.reservations (id, workspace_id, member_id, seat_id, starts_at, ends_at, status) values
  (pg_temp.u('31'), pg_temp.ws(), pg_temp.u('b2'), pg_temp.u('14'), pg_temp.at(9, 1), pg_temp.at(10, 1), 'reserved');
insert into public.closure_days (workspace_id, day, reason)
values (pg_temp.ws(), (pg_temp.at(9, 2) at time zone 'Europe/Paris')::date, 'series refusals');

-- ── a date refused for a reason of its own is skipped, the others book ───────
select set_config('t.v', pg_temp.series(9, 10)::text, true);
select is(jsonb_array_length(current_setting('t.v')::jsonb -> 'booked') || ' booked, '
          || jsonb_array_length(current_setting('t.v')::jsonb -> 'skipped') || ' skipped',
  '1 booked, 2 skipped', 'the seat taken on the second day (23P01) and the closure on the third (DKK01) are skipped');
select is((current_setting('t.v')::jsonb -> 'booked' ->> 0)::timestamptz, pg_temp.at(9),
  'the free first day is the one booked');

-- ── what the series is not asked rightly is refused with a code ──────────────
select throws_ok($$ select pg_temp.series(11, 12, 'monthly') $$, 'DKK41', 'unknown pattern',
  'an unknown pattern: DKK41');
select pg_temp.act_as(pg_temp.u('a1'));
select throws_ok(format($$ select public.create_series(%L, null, %L, %L, 'daily', %L, null, null, null) $$,
                        pg_temp.ws(), pg_temp.at(11), pg_temp.at(12), pg_temp.at(11, 2)),
  'DKK41', 'exactly one of seat, desk, office or level required', 'no place: DKK41');
reset role;

-- ── an error of another kind is not skipped: the whole series is refused ─────
-- a trigger of this test raises, on the second day 11-12 only, a code no booking rule raises
select set_config('t.fail_at', pg_temp.at(11, 1)::text, true);
create function public.zz_809_unexpected() returns trigger language plpgsql as $$
begin
  if new.starts_at = current_setting('t.fail_at', true)::timestamptz then
    raise exception 'an error no booking rule raises' using errcode = 'ZZ809';
  end if;
  return new;
end $$;
create trigger zz_809_unexpected before insert on public.reservations
  for each row execute function public.zz_809_unexpected();
select throws_ok($$ select pg_temp.series(11, 12) $$, 'ZZ809', 'an error no booking rule raises',
  'an unexpected error leaves the series: it is raised, not skipped');
select is((select count(*)::int from public.reservations
            where workspace_id = pg_temp.ws() and starts_at in (pg_temp.at(11), pg_temp.at(11, 1), pg_temp.at(11, 2))),
  0, 'and nothing of that series is written');
drop trigger zz_809_unexpected on public.reservations;

-- ── the loop names its refusals: no catch-all is left ────────────────────────
select ok((select prosrc !~* 'when\s+others' and prosrc ~ 'exclusion_violation'
             from pg_proc
            where oid = ('public.create_series(uuid, uuid, timestamp with time zone, timestamp with time zone, text, '
                         || 'timestamp with time zone, uuid, uuid, uuid)')::regprocedure),
  'create_series names the refusals it skips and catches nothing else');

select * from finish();
rollback;
